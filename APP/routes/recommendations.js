'use strict';

/*
 * "Frequently bought together" recommendations using association rule mining
 * (market basket analysis). Every confirmed sales order is one basket, and a rule
 * A -> B reads "customers who buy product A also buy product B".
 *
 *   Support(A -> B)    = orders containing A and B / all orders
 *   Confidence(A -> B) = orders containing A and B / orders containing A   (= P(B | A))
 *   Lift(A -> B)       = Confidence(A -> B) / (orders containing B / all orders)
 *
 * Lift above 1 means B is bought with A more often than B's overall popularity explains.
 * Rules are limited to product pairs, so all three metrics are computed in SQL and no
 * external machine-learning library is needed.
 */
const express = require('express');

const DEFAULT_MIN_TOGETHER = 5;
const DEFAULT_MIN_LIFT = 1;
const SUGGESTION_LIMIT = 5;
const RULE_LIMIT = 25;

// Fixed, whitelisted ORDER BY clauses (user input never reaches the SQL text).
const RULE_SORTS = {
  lift: 'r.Lift DESC, r.Confidence DESC, r.PairCount DESC',
  confidence: 'r.Confidence DESC, r.Lift DESC, r.PairCount DESC',
  together: 'r.PairCount DESC, r.Lift DESC, r.Confidence DESC'
};

// Common table expressions shared by both endpoints. `pairFilter` is one of two fixed
// strings defined below, never user input.
function ruleCtes(pairFilter) {
  return `
    WITH baskets AS (
        SELECT sod.OrderID, sod.ProductID
          FROM SalesOrderDetail AS sod
          JOIN SalesOrderHeader AS so ON so.OrderID = sod.OrderID
         WHERE so.OrderStatus = 'Confirmed'
    ),
    basket_total AS (
        SELECT COUNT(DISTINCT OrderID) AS TotalOrders
          FROM baskets
    ),
    product_orders AS (
        SELECT ProductID, COUNT(*) AS OrderCount
          FROM baskets
         GROUP BY ProductID
    ),
    pairs AS (
        SELECT a.ProductID AS AntecedentID, b.ProductID AS ConsequentID,
               COUNT(*) AS PairCount
          FROM baskets AS a
          JOIN baskets AS b
            ON b.OrderID = a.OrderID AND b.ProductID <> a.ProductID
         ${pairFilter}
         GROUP BY a.ProductID, b.ProductID
    ),
    rules AS (
        SELECT pairs.AntecedentID, pairs.ConsequentID, pairs.PairCount,
               t.TotalOrders,
               pairs.PairCount * 1.0 / t.TotalOrders AS Support,
               pairs.PairCount * 1.0 / pa.OrderCount AS Confidence,
               (pairs.PairCount * 1.0 / pa.OrderCount) / (pb.OrderCount * 1.0 / t.TotalOrders) AS Lift
          FROM pairs
          JOIN product_orders AS pa ON pa.ProductID = pairs.AntecedentID
          JOIN product_orders AS pb ON pb.ProductID = pairs.ConsequentID
         CROSS JOIN basket_total AS t
    )`;
}

const SUGGESTIONS_SQL = `${ruleCtes('WHERE a.ProductID = ?')}
    SELECT p.ProductID, p.ProductName, pc.CategoryName, p.UnitPrice,
           r.PairCount AS TimesBoughtTogether, r.TotalOrders,
           ROUND(r.Support, 4) AS Support,
           ROUND(r.Confidence, 4) AS Confidence,
           ROUND(r.Lift, 2) AS Lift
      FROM rules AS r
      JOIN Product AS p ON p.ProductID = r.ConsequentID
      JOIN ProductCategory AS pc ON pc.CategoryID = p.CategoryID
     WHERE r.PairCount >= ? AND r.Lift > ?
     ORDER BY r.Lift DESC, r.PairCount DESC, p.ProductName
     LIMIT ${SUGGESTION_LIMIT}`;

function topRulesSql(sortBy) {
  return `${ruleCtes('')}
    SELECT r.AntecedentID, pa.ProductName AS AntecedentName,
           r.ConsequentID, pb.ProductName AS ConsequentName,
           r.PairCount AS TimesBoughtTogether, r.TotalOrders,
           ROUND(r.Support, 4) AS Support,
           ROUND(r.Confidence, 4) AS Confidence,
           ROUND(r.Lift, 2) AS Lift
      FROM rules AS r
      JOIN Product AS pa ON pa.ProductID = r.AntecedentID
      JOIN Product AS pb ON pb.ProductID = r.ConsequentID
     WHERE r.PairCount >= ? AND r.Lift > ?
       AND (? = '' OR pa.ProductName LIKE ? OR pb.ProductName LIKE ?)
     ORDER BY ${RULE_SORTS[sortBy]}, pa.ProductName, pb.ProductName
     LIMIT ${RULE_LIMIT}`;
}

class BadRequest extends Error {}

function readNumber(value, name, { fallback, min, max, integer }) {
  if (value === undefined || value === null || value === '') {
    if (fallback === undefined) throw new BadRequest(`${name} is required.`);
    return fallback;
  }
  const number = Number(value);
  const valid = integer ? Number.isSafeInteger(number) : Number.isFinite(number);
  if (!valid || number < min || number > max) {
    const kind = integer ? 'a whole number' : 'a number';
    throw new BadRequest(`${name} must be ${kind} between ${min} and ${max}.`);
  }
  return number;
}

function readThresholds(query) {
  return {
    minTogether: readNumber(query.minTogether, 'minTogether', { fallback: DEFAULT_MIN_TOGETHER, min: 1, max: 100000, integer: true }),
    minLift: readNumber(query.minLift, 'minLift', { fallback: DEFAULT_MIN_LIFT, min: 0, max: 100000 })
  };
}

// Sends the handler's result as JSON; validation problems become 400 responses and
// database errors go to the application's shared error handler.
function jsonRoute(handler) {
  return async (req, res, next) => {
    try {
      const result = await handler(req);
      if (result.notFound) return res.status(404).json({ error: result.notFound });
      return res.json(result);
    } catch (error) {
      if (error instanceof BadRequest) return res.status(400).json({ error: error.message });
      return next(error);
    }
  };
}

module.exports = function createRecommendationRouter(pool) {
  const router = express.Router();

  // GET /api/recommendations?productId=12&minTogether=5&minLift=1
  // Products most often bought together with one product (used by the order form).
  router.get('/', jsonRoute(async (req) => {
    const productId = readNumber(req.query.productId, 'productId', { min: 1, max: Number.MAX_SAFE_INTEGER, integer: true });
    const { minTogether, minLift } = readThresholds(req.query);
    const [[product]] = await pool.execute(
      'SELECT ProductID, ProductName FROM Product WHERE ProductID = ?', [productId]
    );
    if (!product) return { notFound: 'Product was not found.' };
    const [rows] = await pool.execute(SUGGESTIONS_SQL, [productId, minTogether, minLift]);
    return { product, recommendations: rows };
  }));

  // GET /api/recommendations/rules?search=bike&minTogether=5&minLift=1&sortBy=lift
  // The strongest association rules across all confirmed orders (Recommendations tab).
  router.get('/rules', jsonRoute(async (req) => {
    const { minTogether, minLift } = readThresholds(req.query);
    const sortBy = String(req.query.sortBy || 'lift');
    if (!Object.hasOwn(RULE_SORTS, sortBy)) {
      throw new BadRequest(`sortBy must be one of: ${Object.keys(RULE_SORTS).join(', ')}.`);
    }
    const search = String(req.query.search || '').trim().slice(0, 100);
    const pattern = `%${search}%`;
    const [rows] = await pool.execute(
      topRulesSql(sortBy), [minTogether, minLift, search, pattern, pattern]
    );
    return { rules: rows };
  }));

  return router;
};
