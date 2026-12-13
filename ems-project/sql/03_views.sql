-- Reporting views.
-- "Current" employees are everyone whose status is not TERMINATED.
USE company_ems;

CREATE OR REPLACE VIEW v_employee_directory AS
SELECT e.emp_id,
       e.full_name,
       e.email,
       d.dept_name,
       t.title_name,
       m.full_name AS manager_name,
       e.hire_date,
       e.salary,
       e.status
FROM employees e
JOIN departments d ON d.dept_id = e.dept_id
JOIN job_titles  t ON t.title_id = e.title_id
LEFT JOIN employees m ON m.emp_id = e.manager_id;

CREATE OR REPLACE VIEW v_department_summary AS
SELECT d.dept_id,
       d.dept_name,
       COUNT(e.emp_id)                          AS current_headcount,
       COALESCE(SUM(e.salary), 0)               AS annual_payroll,
       ROUND(AVG(e.salary), 2)                  AS avg_salary,
       d.annual_budget,
       ROUND(COALESCE(SUM(e.salary), 0) / NULLIF(d.annual_budget, 0) * 100, 1) AS budget_used_pct
FROM departments d
LEFT JOIN employees e
       ON e.dept_id = d.dept_id AND e.status <> 'TERMINATED'
GROUP BY d.dept_id, d.dept_name, d.annual_budget;

-- Top-down org chart. Sort by path to get a depth-first reading order.
CREATE OR REPLACE VIEW v_org_chart AS
WITH RECURSIVE chain AS (
    SELECT emp_id,
           full_name,
           manager_id,
           0 AS depth,
           CAST(full_name AS CHAR(1000)) AS path
    FROM employees
    WHERE manager_id IS NULL AND status <> 'TERMINATED'
    UNION ALL
    SELECT e.emp_id,
           e.full_name,
           e.manager_id,
           c.depth + 1,
           CONCAT(c.path, ' > ', e.full_name)
    FROM employees e
    JOIN chain c ON e.manager_id = c.emp_id
    WHERE e.status <> 'TERMINATED'
)
SELECT emp_id,
       CONCAT(REPEAT('    ', depth), full_name) AS indented_name,
       depth,
       path
FROM chain;

-- Weekly hours promised to projects. More than 40 means overbooked.
CREATE OR REPLACE VIEW v_employee_project_load AS
SELECT e.emp_id,
       e.full_name,
       COUNT(pa.project_id)                  AS project_count,
       COALESCE(SUM(pa.hours_per_week), 0)   AS weekly_hours,
       COALESCE(SUM(pa.hours_per_week), 0) > 40 AS is_overbooked
FROM employees e
LEFT JOIN project_assignments pa ON pa.emp_id = e.emp_id
WHERE e.status <> 'TERMINATED'
GROUP BY e.emp_id, e.full_name;
