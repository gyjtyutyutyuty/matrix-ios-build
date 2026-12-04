-- Register the Apple Music client in the Global Control D1 database.
-- Run once against the jvztxnx-global-control database.
INSERT INTO projects (name, slug, key_prefix, status, created_at)
SELECT 'Apple Music', 'apple-music', 'APPLE', 'active', CAST(strftime('%s','now') AS INTEGER)
WHERE NOT EXISTS (SELECT 1 FROM projects WHERE slug = 'apple-music');
