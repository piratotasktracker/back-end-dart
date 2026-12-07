CREATE TABLE roles (
  id SERIAL PRIMARY KEY,
  name TEXT UNIQUE NOT NULL,
  is_admin BOOLEAN NOT NULL DEFAULT FALSE,

  can_create_projects BOOLEAN NOT NULL DEFAULT FALSE,
  can_update_projects BOOLEAN NOT NULL DEFAULT FALSE,
  can_delete_projects BOOLEAN NOT NULL DEFAULT FALSE,
  can_get_projects    BOOLEAN NOT NULL DEFAULT FALSE,

  can_create_tasks BOOLEAN NOT NULL DEFAULT FALSE,
  can_update_tasks BOOLEAN NOT NULL DEFAULT FALSE,
  can_delete_tasks BOOLEAN NOT NULL DEFAULT FALSE,
  can_get_tasks    BOOLEAN NOT NULL DEFAULT FALSE,

  can_update_users BOOLEAN NOT NULL DEFAULT FALSE,
  can_delete_users BOOLEAN NOT NULL DEFAULT FALSE,
  can_get_users    BOOLEAN NOT NULL DEFAULT FALSE,

  can_create_roles BOOLEAN NOT NULL DEFAULT FALSE,
  can_update_roles BOOLEAN NOT NULL DEFAULT FALSE,
  can_delete_roles BOOLEAN NOT NULL DEFAULT FALSE,
  can_get_roles    BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE users (
  id SERIAL PRIMARY KEY,
  email VARCHAR(255) UNIQUE NOT NULL,
  full_name VARCHAR(255) NOT NULL,
  avatar VARCHAR(255),
  password TEXT NOT NULL,
  role INTEGER REFERENCES roles(id),
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE projects (
  id SERIAL PRIMARY KEY,
  name VARCHAR(255) NOT NULL,
  description TEXT,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE tasks (
  id SERIAL PRIMARY KEY,
  name VARCHAR(255) NOT NULL,
  project_id INT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  created_by_id INT NOT NULL REFERENCES users(id),
  assignee_id INT REFERENCES users(id),
  description TEXT,
  status TEXT,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE task_linked_tasks (
  task_id INT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  linked_task_id INT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  PRIMARY KEY (task_id, linked_task_id)
);

CREATE TABLE project_team_members (
  project_id INT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  PRIMARY KEY (project_id, user_id)
);

CREATE TABLE comments (
  id BIGSERIAL PRIMARY KEY,
  task_id INT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  author_id INT REFERENCES users(id) ON DELETE SET NULL,
  text TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Append-only feed. task_id has no foreign key and details keeps a snapshot
-- of names, so events outlive deleted tasks.
CREATE TABLE activities (
  id BIGSERIAL PRIMARY KEY,
  project_id INT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  task_id INT,
  actor_id INT REFERENCES users(id) ON DELETE SET NULL,
  type TEXT NOT NULL,
  details JSONB NOT NULL DEFAULT '{}',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX tasks_project_id_idx ON tasks (project_id);
CREATE INDEX tasks_assignee_id_idx ON tasks (assignee_id);
CREATE INDEX tasks_created_by_id_idx ON tasks (created_by_id);
CREATE INDEX project_team_members_user_id_idx ON project_team_members (user_id);
CREATE INDEX activities_project_id_id_idx ON activities (project_id, id DESC);
CREATE INDEX comments_task_id_id_idx ON comments (task_id, id);
