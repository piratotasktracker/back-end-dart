-- Adds the activity feed.
BEGIN;

CREATE TABLE IF NOT EXISTS activities (
  id BIGSERIAL PRIMARY KEY,
  project_id INT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  task_id INT,
  actor_id INT REFERENCES users(id) ON DELETE SET NULL,
  type TEXT NOT NULL,
  details JSONB NOT NULL DEFAULT '{}',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS activities_project_id_id_idx ON activities (project_id, id DESC);

COMMIT;
