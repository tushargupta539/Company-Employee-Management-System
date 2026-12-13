-- Company Employee Management System: schema
-- Targets MySQL 8.0+ (also runs on MariaDB 10.6+).
-- Running this script drops and recreates the company_ems database.

DROP DATABASE IF EXISTS company_ems;
CREATE DATABASE company_ems CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE company_ems;

-- Reference tables -----------------------------------------------------------

CREATE TABLE departments (
    dept_id        INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    dept_name      VARCHAR(60)   NOT NULL,
    location       VARCHAR(60)   NOT NULL,
    annual_budget  DECIMAL(14,2) NOT NULL,
    created_at     TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (dept_id),
    CONSTRAINT uq_departments_name UNIQUE (dept_name),
    CONSTRAINT ck_departments_budget CHECK (annual_budget >= 0)
) ENGINE=InnoDB;

-- Every job title carries an allowed annual salary band.
-- The salary triggers in 04_routines.sql enforce it.
CREATE TABLE job_titles (
    title_id    INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    title_name  VARCHAR(60)   NOT NULL,
    min_salary  DECIMAL(10,2) NOT NULL,
    max_salary  DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (title_id),
    CONSTRAINT uq_job_titles_name UNIQUE (title_name),
    CONSTRAINT ck_job_titles_band CHECK (min_salary > 0 AND min_salary <= max_salary)
) ENGINE=InnoDB;

-- Employees ------------------------------------------------------------------

CREATE TABLE employees (
    emp_id            INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    first_name        VARCHAR(50)   NOT NULL,
    last_name         VARCHAR(50)   NOT NULL,
    full_name         VARCHAR(101)  AS (CONCAT(first_name, ' ', last_name)) VIRTUAL,
    email             VARCHAR(120)  NOT NULL,
    hire_date         DATE          NOT NULL,
    dept_id           INT UNSIGNED  NOT NULL,
    title_id          INT UNSIGNED  NOT NULL,
    manager_id        INT UNSIGNED  NULL,
    salary            DECIMAL(10,2) NOT NULL,
    status            ENUM('ACTIVE', 'ON_LEAVE', 'TERMINATED') NOT NULL DEFAULT 'ACTIVE',
    termination_date  DATE          NULL,
    PRIMARY KEY (emp_id),
    CONSTRAINT uq_employees_email UNIQUE (email),
    CONSTRAINT fk_employees_dept    FOREIGN KEY (dept_id)    REFERENCES departments (dept_id),
    CONSTRAINT fk_employees_title   FOREIGN KEY (title_id)   REFERENCES job_titles (title_id),
    CONSTRAINT fk_employees_manager FOREIGN KEY (manager_id) REFERENCES employees (emp_id),
    CONSTRAINT ck_employees_salary  CHECK (salary > 0),
    -- "Nobody is their own manager" cannot be a CHECK, because MySQL does not allow
    -- AUTO_INCREMENT columns in CHECK constraints. The BEFORE triggers enforce it.
    CONSTRAINT ck_employees_termination CHECK (
        (status = 'TERMINATED') = (termination_date IS NOT NULL)
        AND (termination_date IS NULL OR termination_date >= hire_date)
    ),
    KEY idx_employees_status_hire (status, hire_date)
) ENGINE=InnoDB;

-- Audit trail filled by trg_employees_salary_audit.
CREATE TABLE salary_history (
    history_id     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    emp_id         INT UNSIGNED    NOT NULL,
    old_salary     DECIMAL(10,2)   NOT NULL,
    new_salary     DECIMAL(10,2)   NOT NULL,
    change_reason  VARCHAR(120)    NOT NULL,
    changed_on     DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (history_id),
    KEY idx_salary_history_emp (emp_id, changed_on),
    CONSTRAINT fk_salary_history_emp FOREIGN KEY (emp_id) REFERENCES employees (emp_id)
) ENGINE=InnoDB;

-- Time and leave -------------------------------------------------------------

CREATE TABLE attendance (
    emp_id     INT UNSIGNED NOT NULL,
    work_date  DATE         NOT NULL,
    check_in   TIME         NOT NULL,
    check_out  TIME         NULL,
    PRIMARY KEY (emp_id, work_date),
    CONSTRAINT fk_attendance_emp FOREIGN KEY (emp_id) REFERENCES employees (emp_id),
    CONSTRAINT ck_attendance_times CHECK (check_out IS NULL OR check_out > check_in)
) ENGINE=InnoDB;

CREATE TABLE leave_requests (
    request_id    INT UNSIGNED NOT NULL AUTO_INCREMENT,
    emp_id        INT UNSIGNED NOT NULL,
    leave_type    ENUM('ANNUAL', 'SICK', 'CASUAL', 'UNPAID') NOT NULL,
    start_date    DATE         NOT NULL,
    end_date      DATE         NOT NULL,
    status        ENUM('PENDING', 'APPROVED', 'REJECTED') NOT NULL DEFAULT 'PENDING',
    reason        VARCHAR(200) NULL,
    requested_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    decided_at    TIMESTAMP    NULL,
    PRIMARY KEY (request_id),
    KEY idx_leave_emp_dates (emp_id, start_date, end_date),
    CONSTRAINT fk_leave_emp FOREIGN KEY (emp_id) REFERENCES employees (emp_id),
    CONSTRAINT ck_leave_dates CHECK (end_date >= start_date)
) ENGINE=InnoDB;

-- Projects -------------------------------------------------------------------

CREATE TABLE projects (
    project_id    INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    project_name  VARCHAR(100)  NOT NULL,
    dept_id       INT UNSIGNED  NOT NULL,
    start_date    DATE          NOT NULL,
    end_date      DATE          NULL,
    budget        DECIMAL(12,2) NOT NULL,
    PRIMARY KEY (project_id),
    CONSTRAINT uq_projects_name UNIQUE (project_name),
    CONSTRAINT fk_projects_dept FOREIGN KEY (dept_id) REFERENCES departments (dept_id),
    CONSTRAINT ck_projects_dates CHECK (end_date IS NULL OR end_date >= start_date),
    CONSTRAINT ck_projects_budget CHECK (budget >= 0)
) ENGINE=InnoDB;

-- Many-to-many between employees and projects.
CREATE TABLE project_assignments (
    project_id      INT UNSIGNED  NOT NULL,
    emp_id          INT UNSIGNED  NOT NULL,
    role_name       VARCHAR(50)   NOT NULL,
    hours_per_week  DECIMAL(4,1)  NOT NULL,
    PRIMARY KEY (project_id, emp_id),
    KEY idx_assignments_emp (emp_id),
    CONSTRAINT fk_assignments_project FOREIGN KEY (project_id) REFERENCES projects (project_id),
    CONSTRAINT fk_assignments_emp     FOREIGN KEY (emp_id)     REFERENCES employees (emp_id),
    CONSTRAINT ck_assignments_hours CHECK (hours_per_week > 0 AND hours_per_week <= 60)
) ENGINE=InnoDB;
