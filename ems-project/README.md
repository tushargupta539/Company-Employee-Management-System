# Company Employee Management System

A MySQL database for a mid-sized company: departments, job titles with salary bands, an employee hierarchy, attendance, leave, salary history and project staffing. It ships with sample data, reporting views, stored procedures, triggers, 14 analytics queries and an automated test script.

## Schema

```mermaid
erDiagram
    departments ||--o{ employees : employs
    job_titles  ||--o{ employees : "has title"
    employees   ||--o{ employees : manages
    employees   ||--o{ salary_history : "salary changes"
    employees   ||--o{ attendance : "clocks in"
    employees   ||--o{ leave_requests : requests
    departments ||--o{ projects : owns
    projects    ||--o{ project_assignments : staffed_by
    employees   ||--o{ project_assignments : works_on
```

| Table | Purpose |
| --- | --- |
| departments | Name, location and annual budget |
| job_titles | Title with a minimum and maximum annual salary |
| employees | Person, department, title, manager (self reference), salary and status |
| salary_history | Audit trail written by a trigger |
| attendance | Check-in and check-out per employee per day |
| leave_requests | Annual, sick, casual and unpaid leave with an approval status |
| projects, project_assignments | Which employee works on which project, and for how many hours a week |

## What is worth reading

Salary bands. A salary must stay inside the band of the employee's job title. Two `BEFORE` triggers enforce this on insert and update, so no application code can bypass it.

Audit trail. An `AFTER UPDATE` trigger writes every salary change to `salary_history`. `sp_give_raise` passes a reason through the session variable `@change_reason`; a plain `UPDATE` is logged as "Manual update".

Self-referencing hierarchy. `employees.manager_id` points back to `employees`. A trigger blocks anyone from becoming their own manager (MySQL does not allow `AUTO_INCREMENT` columns in `CHECK` constraints, so this rule cannot live in the table definition). `v_org_chart` walks the tree with a recursive CTE.

Transactions. `sp_terminate_employee` moves the leaver's direct reports to the leaver's manager, rejects their pending leave and marks them terminated, all in one transaction that rolls back on any error.

Constraints. Foreign keys, unique emails, `CHECK` constraints on dates, hours, budgets and salaries, and an `ENUM` status with a rule that `TERMINATED` and `termination_date` must appear together.

## Quick start

You need MySQL 8.0 or newer, or MariaDB 10.6 or newer.

```bash
git clone https://github.com/tushargupta539/Company-Employee-Management-System.git
cd Company-Employee-Management-System

# Build the database and load the sample data
MYSQL_ARGS="-uroot -p" scripts/setup.sh

# Try the analytics queries
mysql -uroot -p company_ems < sql/05_analytics_queries.sql
```

Running the setup drops and recreates the `company_ems` database.

## Try it

```sql
USE company_ems;

-- Who is in which department, and who do they report to?
SELECT full_name, dept_name, title_name, manager_name FROM v_employee_directory;

-- How much of each budget does payroll use?
SELECT dept_name, annual_payroll, annual_budget, budget_used_pct FROM v_department_summary;

-- Give employee 5 a 10 percent raise and see the audit row
CALL sp_give_raise(5, 10, 'Annual appraisal');
SELECT * FROM salary_history WHERE emp_id = 5;

-- Request leave
CALL sp_request_leave(8, 'CASUAL', '2027-01-05', '2027-01-06', 'Errand', @request_id);
SELECT @request_id;
CALL sp_decide_leave(@request_id, 'APPROVED');
```

## Analytics queries

`sql/05_analytics_queries.sql` has 14 queries. They cover window functions (`RANK`, `DENSE_RANK`, `ROW_NUMBER`, `NTILE`, running totals), recursive CTEs in both directions, anti-joins with `NOT EXISTS`, `GROUP BY ... HAVING`, date arithmetic for leave, and time arithmetic for overtime.

## Tests

```bash
MYSQL_ARGS="-uroot -p" tests/run_tests.sh
```

The script rebuilds the database and runs 36 checks: seed counts, view results, each constraint and trigger, the raise, leave and termination procedures including their failure paths, and a clean run of the analytics file. It exits with a non-zero status if anything fails.

The scripts were run and tested on MariaDB 10.11. They use only features shared with MySQL 8, but they have not been run against a MySQL 8 server yet.

## Project layout

```
sql/
  01_schema.sql              tables, keys and constraints
  02_seed.sql                fictional sample data
  03_views.sql               directory, department summary, org chart, project load
  04_routines.sql            triggers, function and stored procedures
  05_analytics_queries.sql   14 reporting queries
scripts/setup.sh             rebuilds the database
tests/run_tests.sh           automated checks
```

## License

MIT. See [LICENSE](LICENSE).
