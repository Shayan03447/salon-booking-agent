-- n8n stores its own data (workflows, credentials, executions) in a separate database.
-- Runs only when the Postgres volume is created for the first time.
CREATE DATABASE n8n;