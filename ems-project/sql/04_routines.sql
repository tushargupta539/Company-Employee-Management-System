-- Triggers, functions and stored procedures.
-- Run with the mysql client (it understands DELIMITER).
USE company_ems;

DROP TRIGGER IF EXISTS trg_employees_band_insert;
DROP TRIGGER IF EXISTS trg_employees_band_update;
DROP TRIGGER IF EXISTS trg_employees_salary_audit;
DROP FUNCTION  IF EXISTS fn_tenure_years;
DROP PROCEDURE IF EXISTS sp_give_raise;
DROP PROCEDURE IF EXISTS sp_request_leave;
DROP PROCEDURE IF EXISTS sp_decide_leave;
DROP PROCEDURE IF EXISTS sp_terminate_employee;

DELIMITER $$

-- Salary must stay inside the band of the employee's job title ---------------

CREATE TRIGGER trg_employees_band_insert
BEFORE INSERT ON employees
FOR EACH ROW
BEGIN
    DECLARE v_min DECIMAL(10,2);
    DECLARE v_max DECIMAL(10,2);

    IF NEW.manager_id IS NOT NULL AND NEW.manager_id <=> NEW.emp_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'An employee cannot be their own manager';
    END IF;

    SELECT min_salary, max_salary INTO v_min, v_max
    FROM job_titles
    WHERE title_id = NEW.title_id;

    IF NEW.salary < v_min OR NEW.salary > v_max THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Salary is outside the band for this job title';
    END IF;
END$$

CREATE TRIGGER trg_employees_band_update
BEFORE UPDATE ON employees
FOR EACH ROW
BEGIN
    DECLARE v_min DECIMAL(10,2);
    DECLARE v_max DECIMAL(10,2);

    IF NEW.manager_id IS NOT NULL AND NEW.manager_id <=> NEW.emp_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'An employee cannot be their own manager';
    END IF;

    IF NOT (OLD.salary <=> NEW.salary) OR NOT (OLD.title_id <=> NEW.title_id) THEN
        SELECT min_salary, max_salary INTO v_min, v_max
        FROM job_titles
        WHERE title_id = NEW.title_id;

        IF NEW.salary < v_min OR NEW.salary > v_max THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Salary is outside the band for this job title';
        END IF;
    END IF;
END$$

-- Every salary change is logged. A procedure can set @change_reason first;
-- a plain UPDATE is logged as 'Manual update'.

CREATE TRIGGER trg_employees_salary_audit
AFTER UPDATE ON employees
FOR EACH ROW
BEGIN
    IF NOT (OLD.salary <=> NEW.salary) THEN
        INSERT INTO salary_history (emp_id, old_salary, new_salary, change_reason)
        VALUES (NEW.emp_id, OLD.salary, NEW.salary, COALESCE(@change_reason, 'Manual update'));
    END IF;
END$$

-- Years of service, rounded to one decimal place.

CREATE FUNCTION fn_tenure_years(p_hire_date DATE, p_as_of DATE)
RETURNS DECIMAL(5,1)
DETERMINISTIC
BEGIN
    RETURN ROUND(DATEDIFF(p_as_of, p_hire_date) / 365.25, 1);
END$$

-- Give a percentage raise (0 to 50 percent) to a current employee ------------

CREATE PROCEDURE sp_give_raise(
    IN p_emp_id  INT UNSIGNED,
    IN p_percent DECIMAL(5,2),
    IN p_reason  VARCHAR(120)
)
BEGIN
    DECLARE v_salary DECIMAL(10,2);
    DECLARE v_status VARCHAR(12);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @change_reason = NULL;
        RESIGNAL;
    END;

    IF p_percent <= 0 OR p_percent > 50 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Raise percent must be above 0 and at most 50';
    END IF;

    SELECT salary, status INTO v_salary, v_status
    FROM employees
    WHERE emp_id = p_emp_id
    FOR UPDATE;

    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Employee not found';
    END IF;
    IF v_status = 'TERMINATED' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot change the salary of a terminated employee';
    END IF;

    SET @change_reason = p_reason;
    UPDATE employees
    SET salary = ROUND(v_salary * (1 + p_percent / 100), 2)
    WHERE emp_id = p_emp_id;
    SET @change_reason = NULL;
END$$

-- Create a leave request, refusing overlaps with pending or approved leave ----

CREATE PROCEDURE sp_request_leave(
    IN  p_emp_id     INT UNSIGNED,
    IN  p_type       VARCHAR(10),
    IN  p_start      DATE,
    IN  p_end        DATE,
    IN  p_reason     VARCHAR(200),
    OUT p_request_id INT UNSIGNED
)
BEGIN
    DECLARE v_status VARCHAR(12);

    IF p_end < p_start THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Leave end date is before the start date';
    END IF;

    SELECT status INTO v_status FROM employees WHERE emp_id = p_emp_id;
    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Employee not found';
    END IF;
    IF v_status = 'TERMINATED' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Terminated employees cannot request leave';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM leave_requests
        WHERE emp_id = p_emp_id
          AND status IN ('PENDING', 'APPROVED')
          AND start_date <= p_end
          AND end_date   >= p_start
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Leave overlaps with an existing request';
    END IF;

    INSERT INTO leave_requests (emp_id, leave_type, start_date, end_date, reason)
    VALUES (p_emp_id, p_type, p_start, p_end, p_reason);

    SET p_request_id = LAST_INSERT_ID();
END$$

-- Approve or reject a pending request ----------------------------------------

CREATE PROCEDURE sp_decide_leave(
    IN p_request_id INT UNSIGNED,
    IN p_decision   VARCHAR(10)
)
BEGIN
    DECLARE v_status VARCHAR(10);

    IF p_decision NOT IN ('APPROVED', 'REJECTED') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Decision must be APPROVED or REJECTED';
    END IF;

    SELECT status INTO v_status
    FROM leave_requests
    WHERE request_id = p_request_id
    FOR UPDATE;

    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Leave request not found';
    END IF;
    IF v_status <> 'PENDING' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only pending requests can be decided';
    END IF;

    UPDATE leave_requests
    SET status = p_decision, decided_at = NOW()
    WHERE request_id = p_request_id;
END$$

-- Terminate an employee in one transaction: direct reports move up to the
-- leaver's manager and any pending leave is rejected -------------------------

CREATE PROCEDURE sp_terminate_employee(
    IN p_emp_id    INT UNSIGNED,
    IN p_term_date DATE
)
BEGIN
    DECLARE v_manager INT UNSIGNED;
    DECLARE v_status  VARCHAR(12);
    DECLARE v_reports INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT manager_id, status INTO v_manager, v_status
    FROM employees
    WHERE emp_id = p_emp_id
    FOR UPDATE;

    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Employee not found';
    END IF;
    IF v_status = 'TERMINATED' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Employee is already terminated';
    END IF;

    SELECT COUNT(*) INTO v_reports
    FROM employees
    WHERE manager_id = p_emp_id AND status <> 'TERMINATED';

    IF v_reports > 0 AND v_manager IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Top-level manager has direct reports; reassign them first';
    END IF;

    UPDATE employees
    SET manager_id = v_manager
    WHERE manager_id = p_emp_id AND status <> 'TERMINATED';

    UPDATE employees
    SET status = 'TERMINATED', termination_date = p_term_date
    WHERE emp_id = p_emp_id;

    UPDATE leave_requests
    SET status = 'REJECTED', decided_at = NOW()
    WHERE emp_id = p_emp_id AND status = 'PENDING';

    COMMIT;
END$$

DELIMITER ;
