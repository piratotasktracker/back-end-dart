CREATE TABLE users (
  id SERIAL PRIMARY KEY,   -- auto-increment for primary key
  email VARCHAR(255) UNIQUE NOT NULL,
  full_name VARCHAR(255) NOT NULL,
  avatar VARCHAR(255),
  password TEXT NOT NULL,  -- encrypted password
  role INTEGER NOT NULL,  -- Enum can be added for validation (e.g., 'admin', 'user')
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
  project_id INT NOT NULL REFERENCES projects(id),  -- Foreign key reference to projects
  created_by_id INT NOT NULL REFERENCES users(id),  -- Foreign key reference to users
  assignee_id INT REFERENCES users(id),  -- Nullable foreign key reference to users
  description TEXT,
  created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE task_linked_tasks (
  task_id INT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,  -- Foreign key to task
  linked_task_id INT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,  -- Foreign key to another task
  PRIMARY KEY (task_id, linked_task_id)
);
CREATE TABLE project_team_members (
  project_id INT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  user_id INT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  PRIMARY KEY (project_id, user_id)
);
CREATE TABLE roles (
    id SERIAL PRIMARY KEY,
    name TEXT UNIQUE NOT NULL,

    -- Projects
    can_create_projects BOOLEAN DEFAULT FALSE,
    can_update_projects BOOLEAN DEFAULT FALSE,
    can_delete_projects BOOLEAN DEFAULT FALSE,
    can_get_projects    BOOLEAN DEFAULT FALSE,

    -- Tasks
    can_create_tasks BOOLEAN DEFAULT FALSE,
    can_update_tasks BOOLEAN DEFAULT FALSE,
    can_delete_tasks BOOLEAN DEFAULT FALSE,
    can_get_tasks    BOOLEAN DEFAULT FALSE,

    -- Users
    can_update_users BOOLEAN DEFAULT FALSE,
    can_delete_users BOOLEAN DEFAULT FALSE,
    can_get_users    BOOLEAN DEFAULT FALSE,

    -- Roles
    can_create_roles BOOLEAN DEFAULT FALSE,
    can_update_roles BOOLEAN DEFAULT FALSE,
    can_delete_roles BOOLEAN DEFAULT FALSE,
    can_get_roles    BOOLEAN DEFAULT FALSE
);
