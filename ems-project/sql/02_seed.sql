-- Sample data. All people and addresses are fictional.
-- Salaries are annual, in INR.
USE company_ems;

INSERT INTO departments (dept_id, dept_name, location, annual_budget) VALUES
(1, 'Executive',       'Noida',  7000000.00),
(2, 'Engineering',     'Noida', 14000000.00),
(3, 'Human Resources', 'Noida',  3500000.00),
(4, 'Sales',           'Mumbai', 5000000.00),
(5, 'Finance',         'Mumbai', 4000000.00);

INSERT INTO job_titles (title_id, title_name, min_salary, max_salary) VALUES
(1,  'Chief Executive Officer',   4000000.00, 9000000.00),
(2,  'Engineering Manager',       1800000.00, 3200000.00),
(3,  'Senior Software Engineer',  1400000.00, 2400000.00),
(4,  'Software Engineer',          600000.00, 1400000.00),
(5,  'QA Engineer',                500000.00, 1100000.00),
(6,  'HR Manager',                1200000.00, 2200000.00),
(7,  'HR Executive',               350000.00,  800000.00),
(8,  'Sales Manager',             1200000.00, 2400000.00),
(9,  'Sales Executive',            400000.00, 1000000.00),
(10, 'Finance Manager',           1400000.00, 2600000.00),
(11, 'Accountant',                 450000.00, 1000000.00);

-- Managers are inserted before their reports so the self-referencing
-- foreign key is satisfied row by row.
INSERT INTO employees
    (emp_id, first_name, last_name, email, hire_date, dept_id, title_id, manager_id, salary, status, termination_date)
VALUES
(1,  'Rajesh',    'Malhotra',  'rajesh.malhotra@example.com',  '2016-04-01', 1, 1,  NULL, 6500000.00, 'ACTIVE',     NULL),
(2,  'Neha',      'Kapoor',    'neha.kapoor@example.com',      '2018-06-15', 2, 2,  1,    2800000.00, 'ACTIVE',     NULL),
(3,  'Arjun',     'Mehta',     'arjun.mehta@example.com',      '2019-02-11', 2, 3,  2,    2000000.00, 'ACTIVE',     NULL),
(4,  'Sneha',     'Iyer',      'sneha.iyer@example.com',       '2019-09-02', 2, 3,  2,    1900000.00, 'ACTIVE',     NULL),
(5,  'Rahul',     'Verma',     'rahul.verma@example.com',      '2021-01-18', 2, 4,  3,    1100000.00, 'ACTIVE',     NULL),
(6,  'Ishita',    'Sharma',    'ishita.sharma@example.com',    '2021-07-05', 2, 4,  3,     950000.00, 'ACTIVE',     NULL),
(7,  'Karan',     'Singh',     'karan.singh@example.com',      '2022-03-14', 2, 4,  4,     850000.00, 'ACTIVE',     NULL),
(8,  'Pooja',     'Nair',      'pooja.nair@example.com',       '2022-08-22', 2, 5,  4,     780000.00, 'ACTIVE',     NULL),
(9,  'Vikram',    'Rao',       'vikram.rao@example.com',       '2023-05-08', 2, 4,  4,     720000.00, 'ACTIVE',     NULL),
(10, 'Anjali',    'Desai',     'anjali.desai@example.com',     '2017-10-09', 3, 6,  1,    1900000.00, 'ACTIVE',     NULL),
(11, 'Mohit',     'Bansal',    'mohit.bansal@example.com',     '2020-11-23', 3, 7,  10,    620000.00, 'ACTIVE',     NULL),
(12, 'Divya',     'Joshi',     'divya.joshi@example.com',      '2023-01-16', 3, 7,  10,    480000.00, 'ACTIVE',     NULL),
(13, 'Sandeep',   'Kulkarni',  'sandeep.kulkarni@example.com', '2018-01-29', 4, 8,  1,    2100000.00, 'ACTIVE',     NULL),
(14, 'Meera',     'Pillai',    'meera.pillai@example.com',     '2020-06-01', 4, 9,  13,    850000.00, 'ACTIVE',     NULL),
(15, 'Aditya',    'Choudhary', 'aditya.choudhary@example.com', '2021-10-11', 4, 9,  13,    720000.00, 'ACTIVE',     NULL),
(16, 'Tanvi',     'Agarwal',   'tanvi.agarwal@example.com',    '2022-12-05', 4, 9,  13,    600000.00, 'ACTIVE',     NULL),
(17, 'Farhan',    'Qureshi',   'farhan.qureshi@example.com',   '2019-07-15', 5, 10, 1,    2200000.00, 'ACTIVE',     NULL),
(18, 'Riya',      'Saxena',    'riya.saxena@example.com',      '2021-04-19', 5, 11, 17,    780000.00, 'ACTIVE',     NULL),
(19, 'Naveen',    'Reddy',     'naveen.reddy@example.com',     '2024-02-12', 5, 11, 17,    560000.00, 'ACTIVE',     NULL),
(20, 'Kavya',     'Menon',     'kavya.menon@example.com',      '2024-06-03', 2, 4,  3,     640000.00, 'ACTIVE',     NULL),
(21, 'Siddharth', 'Jain',      'siddharth.jain@example.com',   '2020-09-14', 2, 5,  4,     700000.00, 'TERMINATED', '2026-03-31'),
(22, 'Lakshmi',   'Bhat',      'lakshmi.bhat@example.com',     '2025-01-20', 3, 7,  10,    450000.00, 'ON_LEAVE',   NULL);

-- Past raises, inserted directly because the audit trigger only fires on UPDATE.
INSERT INTO salary_history (emp_id, old_salary, new_salary, change_reason, changed_on) VALUES
(3,  1800000.00, 2000000.00, 'Promotion to senior engineer', '2024-04-01 10:00:00'),
(5,   950000.00, 1100000.00, 'Annual appraisal',             '2025-04-01 10:00:00'),
(14,  750000.00,  850000.00, 'Annual appraisal',             '2025-04-01 10:00:00'),
(18,  700000.00,  780000.00, 'Annual appraisal',             '2025-04-01 10:00:00'),
(2,  2500000.00, 2800000.00, 'Annual appraisal',             '2025-04-01 10:00:00');

INSERT INTO leave_requests (emp_id, leave_type, start_date, end_date, status, reason, requested_at, decided_at) VALUES
(5,  'ANNUAL', '2026-12-09', '2026-12-10', 'APPROVED', 'Family function',  '2026-11-25 11:00:00', '2026-11-26 09:30:00'),
(14, 'SICK',   '2026-12-08', '2026-12-08', 'APPROVED', 'Fever',            '2026-12-08 08:15:00', '2026-12-08 08:45:00'),
(8,  'ANNUAL', '2026-12-24', '2026-12-31', 'PENDING',  'Year-end trip',    '2026-12-02 16:20:00', NULL),
(3,  'CASUAL', '2026-11-02', '2026-11-02', 'APPROVED', 'Personal errand',  '2026-10-30 10:05:00', '2026-10-30 12:00:00'),
(11, 'ANNUAL', '2026-01-12', '2026-01-16', 'APPROVED', 'Travel',           '2025-12-20 14:00:00', '2025-12-21 10:00:00'),
(16, 'UNPAID', '2026-10-05', '2026-10-09', 'REJECTED', 'Personal',         '2026-09-20 09:00:00', '2026-09-22 09:00:00'),
(22, 'SICK',   '2026-12-01', '2026-12-20', 'APPROVED', 'Recovery',         '2026-12-01 09:00:00', '2026-12-01 10:00:00');

-- One working week (Mon 7 Dec to Fri 11 Dec 2026) for every ACTIVE employee,
-- skipping days covered by an approved leave. Times are derived from emp_id so
-- the data is the same on every run.
INSERT INTO attendance (emp_id, work_date, check_in, check_out)
SELECT e.emp_id,
       d.work_date,
       ADDTIME('09:00:00', SEC_TO_TIME((e.emp_id MOD 4) * 600)),
       ADDTIME('17:30:00', SEC_TO_TIME(((e.emp_id + DAYOFWEEK(d.work_date)) MOD 5) * 1800))
FROM employees e
CROSS JOIN (
    SELECT DATE '2026-12-07' AS work_date UNION ALL
    SELECT DATE '2026-12-08' UNION ALL
    SELECT DATE '2026-12-09' UNION ALL
    SELECT DATE '2026-12-10' UNION ALL
    SELECT DATE '2026-12-11'
) d
WHERE e.status = 'ACTIVE'
  AND NOT EXISTS (
      SELECT 1
      FROM leave_requests lr
      WHERE lr.emp_id = e.emp_id
        AND lr.status = 'APPROVED'
        AND d.work_date BETWEEN lr.start_date AND lr.end_date
  );

INSERT INTO projects (project_id, project_name, dept_id, start_date, end_date, budget) VALUES
(1, 'Customer Portal Revamp', 2, '2026-01-05', '2026-12-31', 3500000.00),
(2, 'Payroll Automation',     5, '2026-03-01', '2027-02-28', 1800000.00),
(3, 'Campus Hiring Drive',    3, '2026-11-01', '2027-03-31',  600000.00),
(4, 'Sales CRM Migration',    4, '2026-06-01', '2027-01-31', 2200000.00),
(5, 'Data Platform',          2, '2026-02-02', '2027-06-30', 5000000.00);

INSERT INTO project_assignments (project_id, emp_id, role_name, hours_per_week) VALUES
(1, 2,  'Project Lead',  10.0),
(1, 3,  'Tech Lead',     20.0),
(1, 5,  'Developer',     25.0),
(1, 6,  'Developer',     30.0),
(1, 8,  'QA',            20.0),
(5, 3,  'Developer',     15.0),
(5, 4,  'Tech Lead',     20.0),
(5, 7,  'Developer',     30.0),
(5, 9,  'Developer',     35.0),
(5, 20, 'Developer',     40.0),
(5, 6,  'Developer',     15.0),
(5, 8,  'QA',            15.0),
(2, 17, 'Sponsor',        5.0),
(2, 18, 'Analyst',       20.0),
(2, 19, 'Analyst',       25.0),
(2, 7,  'Developer',     10.0),
(3, 10, 'Sponsor',        5.0),
(3, 11, 'Coordinator',   25.0),
(3, 12, 'Coordinator',   30.0),
(4, 13, 'Sponsor',        8.0),
(4, 14, 'Analyst',       20.0),
(4, 15, 'Analyst',       30.0),
(4, 16, 'Analyst',       32.0),
(4, 5,  'Developer',     10.0);
