#!/usr/bin/env bash
# Rebuilds the database and checks constraints, triggers, views and procedures.
# Usage: tests/run_tests.sh
# Connection options go in MYSQL_ARGS, for example: MYSQL_ARGS="-uroot -p" tests/run_tests.sh
set -u

MYSQL_BIN="${MYSQL_BIN:-mysql}"
MYSQL_ARGS="${MYSQL_ARGS:--uroot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

pass=0
fail=0

# Runs one SQL string and prints the raw output (stdout and stderr).
sql() {
    # shellcheck disable=SC2086
    "$MYSQL_BIN" $MYSQL_ARGS -N -B company_ems -e "$1" 2>&1
}

assert_eq() {
    local name="$1" expected="$2" actual="$3"
    if [ "$expected" = "$actual" ]; then
        pass=$((pass + 1)); echo "PASS  $name"
    else
        fail=$((fail + 1)); echo "FAIL  $name"
        echo "      expected: $expected"
        echo "      actual:   $actual"
    fi
}

# Passes when the statement fails and the error message contains the text.
assert_error() {
    local name="$1" needle="$2" statement="$3" out
    out="$(sql "$statement")"
    if [[ "$out" == *"$needle"* ]]; then
        pass=$((pass + 1)); echo "PASS  $name"
    else
        fail=$((fail + 1)); echo "FAIL  $name"
        echo "      expected error containing: $needle"
        echo "      actual output:             $out"
    fi
}

echo "Rebuilding database"
MYSQL_BIN="$MYSQL_BIN" MYSQL_ARGS="$MYSQL_ARGS" "$ROOT/scripts/setup.sh" > /dev/null || { echo "Setup failed"; exit 1; }
echo

# Seed data and views -----------------------------------------------------------
assert_eq "seed has 22 employees"            "22" "$(sql 'SELECT COUNT(*) FROM employees')"
assert_eq "seed has 20 ACTIVE employees"     "20" "$(sql "SELECT COUNT(*) FROM employees WHERE status='ACTIVE'")"
assert_eq "Engineering headcount and payroll" $'9\t11740000.00' \
    "$(sql "SELECT current_headcount, annual_payroll FROM v_department_summary WHERE dept_name='Engineering'")"
assert_eq "departments above 90% of budget" "Executive,Human Resources" \
    "$(sql "SELECT GROUP_CONCAT(dept_name ORDER BY dept_name) FROM v_department_summary WHERE budget_used_pct > 90")"
assert_eq "only Ishita Sharma is overbooked" "Ishita Sharma" \
    "$(sql "SELECT GROUP_CONCAT(full_name) FROM v_employee_project_load WHERE is_overbooked")"
assert_eq "org chart lists 21 current employees" "21" "$(sql 'SELECT COUNT(*) FROM v_org_chart')"
assert_eq "org chart is 4 levels deep" "3" "$(sql 'SELECT MAX(depth) FROM v_org_chart')"
assert_eq "no attendance on approved leave day" "0" \
    "$(sql "SELECT COUNT(*) FROM attendance WHERE emp_id=14 AND work_date='2026-12-08'")"
assert_eq "tenure function" "2.0" "$(sql "SELECT fn_tenure_years('2020-01-01','2022-01-01')")"

# Constraints and triggers --------------------------------------------------------
assert_error "duplicate email rejected" "Duplicate entry" \
    "INSERT INTO employees (first_name,last_name,email,hire_date,dept_id,title_id,manager_id,salary)
     VALUES ('A','B','rajesh.malhotra@example.com','2026-01-01',2,4,2,700000)"
assert_error "salary above job band rejected on insert" "outside the band" \
    "INSERT INTO employees (first_name,last_name,email,hire_date,dept_id,title_id,manager_id,salary)
     VALUES ('A','B','a.b@example.com','2026-01-01',2,4,2,5000000)"
assert_error "own manager rejected" "own manager" \
    "UPDATE employees SET manager_id = emp_id WHERE emp_id = 5"
assert_error "attendance check-out before check-in rejected" "CONSTRAINT" \
    "INSERT INTO attendance (emp_id,work_date,check_in,check_out) VALUES (1,'2026-12-12','10:00','09:00')"
assert_error "terminated flag needs a termination date" "CONSTRAINT" \
    "UPDATE employees SET status='TERMINATED' WHERE emp_id=2"
assert_error "unknown department rejected by foreign key" "foreign key constraint" \
    "INSERT INTO employees (first_name,last_name,email,hire_date,dept_id,title_id,manager_id,salary)
     VALUES ('A','B','c.d@example.com','2026-01-01',99,4,2,700000)"

# Raises and the salary audit trigger -----------------------------------------------
sql "CALL sp_give_raise(5, 10, 'Annual appraisal')" > /dev/null
assert_eq "raise applied" "1210000.00" "$(sql 'SELECT salary FROM employees WHERE emp_id=5')"
assert_eq "raise logged with reason" $'1100000.00\t1210000.00\tAnnual appraisal' \
    "$(sql "SELECT old_salary,new_salary,change_reason FROM salary_history WHERE emp_id=5 ORDER BY history_id DESC LIMIT 1")"
assert_error "raise beyond band rejected" "outside the band" "CALL sp_give_raise(5, 50, 'Too big')"
assert_eq "failed raise left salary unchanged" "1210000.00" "$(sql 'SELECT salary FROM employees WHERE emp_id=5')"
assert_error "raise percent above 50 rejected" "at most 50" "CALL sp_give_raise(5, 60, 'x')"
assert_error "raise for terminated employee rejected" "terminated" "CALL sp_give_raise(21, 5, 'x')"
sql "UPDATE employees SET salary = salary + 1000 WHERE emp_id = 6" > /dev/null
assert_eq "plain UPDATE logged as Manual update" "Manual update" \
    "$(sql 'SELECT change_reason FROM salary_history WHERE emp_id=6 ORDER BY history_id DESC LIMIT 1')"

# Leave workflow ---------------------------------------------------------------------
assert_error "overlapping leave rejected" "overlaps" \
    "CALL sp_request_leave(8, 'ANNUAL', '2026-12-26', '2026-12-28', 'x', @id)"
assert_error "leave end before start rejected" "before the start" \
    "CALL sp_request_leave(8, 'ANNUAL', '2027-01-09', '2027-01-05', 'x', @id)"
assert_eq "new leave request is PENDING" "PENDING" \
    "$(sql "CALL sp_request_leave(8, 'CASUAL', '2027-01-05', '2027-01-06', 'Errand', @id); SELECT status FROM leave_requests WHERE request_id = @id")"
assert_error "decision must be valid" "APPROVED or REJECTED" "CALL sp_decide_leave(1, 'MAYBE')"
assert_error "already decided request cannot be decided again" "Only pending" "CALL sp_decide_leave(1, 'APPROVED')"
sql "CALL sp_decide_leave(3, 'APPROVED')" > /dev/null
assert_eq "pending request approved" "APPROVED" "$(sql 'SELECT status FROM leave_requests WHERE request_id=3')"

# Termination -----------------------------------------------------------------------
assert_error "CEO with reports cannot be terminated" "reassign them first" \
    "CALL sp_terminate_employee(1, '2026-12-13')"
assert_eq "failed termination rolled back" "ACTIVE" "$(sql 'SELECT status FROM employees WHERE emp_id=1')"
sql "CALL sp_request_leave(3, 'ANNUAL', '2027-02-01', '2027-02-03', 'Trip', @id)" > /dev/null
sql "CALL sp_terminate_employee(3, '2026-12-13')" > /dev/null
assert_eq "employee marked TERMINATED" $'TERMINATED\t2026-12-13' \
    "$(sql 'SELECT status, termination_date FROM employees WHERE emp_id=3')"
assert_eq "direct reports moved to leaver's manager" "2,2,2" \
    "$(sql 'SELECT GROUP_CONCAT(manager_id ORDER BY emp_id) FROM employees WHERE emp_id IN (5,6,20)')"
assert_eq "pending leave of leaver rejected" "REJECTED" \
    "$(sql "SELECT status FROM leave_requests WHERE emp_id=3 AND start_date='2027-02-01'")"
assert_error "terminating twice rejected" "already terminated" "CALL sp_terminate_employee(3, '2026-12-14')"
assert_eq "org chart now lists 20 current employees" "20" "$(sql 'SELECT COUNT(*) FROM v_org_chart')"

# Analytics file must run without errors -----------------------------------------------
# shellcheck disable=SC2086
if "$MYSQL_BIN" $MYSQL_ARGS company_ems < "$ROOT/sql/05_analytics_queries.sql" > /dev/null 2>&1; then
    pass=$((pass + 1)); echo "PASS  analytics queries run cleanly"
else
    fail=$((fail + 1)); echo "FAIL  analytics queries run cleanly"
fi

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
