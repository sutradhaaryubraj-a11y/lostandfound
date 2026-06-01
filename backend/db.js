const { Pool } = require('pg');

const pool = new Pool({
  user: 'postgres',
  host: 'localhost',
  database: 'lost_found',
  password: 'Yubraj@1234',
  port: 5432,
});

module.exports = pool;