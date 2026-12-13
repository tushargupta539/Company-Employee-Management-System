-- Analytics queries. Read-only; safe to run at any time after setup.
USE company_ems;

-- 1. Salary rank inside each department (RANK leaves gaps on ties, DENSE_RANK does not)
SELECT d.dept_name,
       e.full_name,
       e.salary,
       RANK()       OVER (PARTITION BY e.dept_id ORDER BY e.salary DESC) AS salary_rank,
       DENSE_RANK() OVER (PARTITION BY e.dept_id ORDER BY e.salary DESC) AS dense_rank_in_dept
FROM employees e
JOIN departments d ON d.dept_id = e.dept_id
WHERE e.status <> 'TERMINATED'
ORDER BY d.dept_name, salary_rank, e.full_name;

-- 2. Employees paid above their department average
SELECT dept_name, full_name, salary, dept_avg, ROUND(salary - dept_avg, 2) AS above_avg_by
FROM (
    SELECT d.dept_name,
           e.full_name,
           e.salary,
           ROUND(AVG(e.salary) OVER (PARTITION BY e.dept_id), 2) AS dept_avg
    FROM employees e
    JOIN departments d ON d.dept_id = e.dept_id
    WHERE e.status <> 'TERMINATED'
) t
WHERE salary > dept_avg
ORDER BY above_avg_by DESC;

-- 3. Two highest earners per department
WITH ranked AS (
    SELECT d.dept_name,
           e.full_name,
           e.salary,
           ROW_NUMBER() OVER (PARTITION BY e.dept_id ORDER BY e.salary DESC, e.emp_id) AS rn
    FROM employees e
    JOIN departments d ON d.dept_id = e.dept_id
    WHERE e.status <> 'TERMINATED'
)
SELECT dept_name, full_name, salary
FROM ranked
WHERE rn <= 2
ORDER BY dept_name, rn;

-- 4. Hires per year with a running total
SELECT hire_year,
       hires,
       SUM(hires) OVER (ORDER BY hire_year) AS cumulative_hires
FROM (
    SELECT YEAR(hire_date) AS hire_year, COUNT(*) AS hires
    FROM employees
    GROUP BY YEAR(hire_date)
) y
ORDER BY hire_year;

-- 5. Managers with the most direct reports
SELECT m.full_name AS manager,
       COUNT(e.emp_id) AS direct_reports
FROM employees m
JOIN employees e ON e.manager_id = m.emp_id AND e.status <> 'TERMINATED'
WHERE m.status <> 'TERMINATED'
GROUP BY m.emp_id, m.full_name
HAVING COUNT(e.emp_id) >= 3
ORDER BY direct_reports DESC, manager;

-- 6. Hours worked in the week of 7 Dec 2026, for anyone above 40 hours
SELECT e.full_name,
       ROUND(SUM(TIME_TO_SEC(TIMEDIFF(a.check_out, a.check_in))) / 3600, 2)      AS hours_worked,
       ROUND(SUM(TIME_TO_SEC(TIMEDIFF(a.check_out, a.check_in))) / 3600 - 40, 2) AS overtime_hours
FROM attendance a
JOIN employees e ON e.emp_id = a.emp_id
WHERE a.work_date BETWEEN '2026-12-07' AND '2026-12-11'
GROUP BY e.emp_id, e.full_name
HAVING hours_worked > 40
ORDER BY hours_worked DESC, e.full_name;

-- 7. Approved leave days taken in 2026, clipped to the calendar year
SELECT e.full_name,
       SUM(DATEDIFF(LEAST(lr.end_date, '2026-12-31'),
                    GREATEST(lr.start_date, '2026-01-01')) + 1) AS approved_leave_days
FROM leave_requests lr
JOIN employees e ON e.emp_id = lr.emp_id
WHERE lr.status = 'APPROVED'
  AND lr.end_date >= '2026-01-01'
  AND lr.start_date <= '2026-12-31'
GROUP BY e.emp_id, e.full_name
ORDER BY approved_leave_days DESC, e.full_name;

-- 8. Overbooked people (more than 40 hours a week promised to projects)
SELECT emp_id, full_name, project_count, weekly_hours
FROM v_employee_project_load
WHERE is_overbooked
ORDER BY weekly_hours DESC;

-- 9. Departments that have used more than 90 percent of their budget on payroll
SELECT dept_name, annual_payroll, annual_budget, budget_used_pct
FROM v_department_summary
WHERE budget_used_pct > 90
ORDER BY budget_used_pct DESC;

-- 10. Salary quartiles across the company (1 = lowest paid quarter)
SELECT full_name,
       salary,
       NTILE(4) OVER (ORDER BY salary) AS salary_quartile
FROM employees
WHERE status <> 'TERMINATED'
ORDER BY salary_quartile, salary;

-- 11. Reporting chain from one employee up to the CEO (change @emp to try others)
SET @emp := 9;
WITH RECURSIVE chain AS (
    SELECT emp_id, full_name, manager_id, 0 AS level
    FROM employees
    WHERE emp_id = @emp
    UNION ALL
    SELECT m.emp_id, m.full_name, m.manager_id, c.level + 1
    FROM employees m
    JOIN chain c ON m.emp_id = c.manager_id
)
SELECT level, full_name FROM chain ORDER BY level;

-- 12. Current employees who are not on any project (anti-join)
SELECT e.emp_id, e.full_name, e.status
FROM employees e
WHERE e.status <> 'TERMINATED'
  AND NOT EXISTS (SELECT 1 FROM project_assignments pa WHERE pa.emp_id = e.emp_id)
ORDER BY e.emp_id;

-- 13. Salary history for one employee with the size of each change
SELECT emp_id,
       changed_on,
       old_salary,
       new_salary,
       ROUND((new_salary - old_salary) / old_salary * 100, 1) AS change_pct,
       change_reason
FROM salary_history
WHERE emp_id = 5
ORDER BY changed_on;

-- 14. Org chart, depth-first
SELECT indented_name FROM v_org_chart ORDER BY path;
