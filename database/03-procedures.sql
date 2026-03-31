-- 1. Procedure: sp_add_audit_log
DELIMITER //

DROP PROCEDURE IF EXISTS sp_add_audit_log //

CREATE PROCEDURE sp_add_audit_log(
	IN actor VARCHAR(50),
    IN action VARCHAR(50),
    IN detail TEXT,
    IN status VARCHAR(20),
    IN error_code VARCHAR(20)
)
BEGIN
	INSERT INTO audit_log (log_time, actor, action, detail, status, error_code)
    VALUES (NOW(), actor, action, detail, status, error_code);
END //

DELIMITER ;

-- 2. Procedure: sp_transfer_room
DELIMITER //

DROP PROCEDURE IF EXISTS sp_transfer_room //

CREATE PROCEDURE sp_transfer_room(
    IN p_student_id INT,
    IN p_new_room_id INT
)
BEGIN
    DECLARE v_old_contract_id INT;
    DECLARE v_end_date DATE;
    DECLARE v_curr_occ TINYINT UNSIGNED;
    DECLARE v_capacity INT UNSIGNED;
    
-- Adit_log Handler
	DECLARE v_sqlstate VARCHAR(5);
    DECLARE v_message TEXT;
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION 
    BEGIN
        -- Catch the specific SQL error code and message
        GET DIAGNOSTICS CONDITION 1
			v_sqlstate = RETURNED_SQLSTATE,
            v_message = MESSAGE_TEXT;
            
		-- Log the failure
        CALL sp_add_audit_log(USER(), 'sp_transfer_room', v_message, 'FAILED', v_sqlstate); 
        
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

	-- 1. Find the student's active contract
    SELECT contract_id, end_date INTO v_old_contract_id, v_end_date
    FROM contracts
    WHERE student_id = p_student_id AND status = 'active'
    LIMIT 1;

    IF v_old_contract_id IS NOT NULL THEN
	-- 2. Your logic: Check if contract is expired
	-- If today > end_date, consider the old contract naturally ended
	-- Here we update the old contract to 'ended' to free the student
        UPDATE contracts 
        SET status = 'ended', 
            end_date = IF(v_end_date < CURDATE(), v_end_date, CURDATE())
        WHERE contract_id = v_old_contract_id;
    END IF;
    
    -- 2.5. Lock new room and check capacity (BR-01, BR-03)
    SELECT current_occupancy, capacity
    INTO v_curr_occ, v_capacity
    FROM rooms
    WHERE room_id = p_new_room_id
    FOR UPDATE;

    IF v_curr_occ >= v_capacity THEN
        SIGNAL SQLSTATE '45000'
		SET MESSAGE_TEXT = 'Room is full or exceeds capacity';
    END IF;

    -- 3. Create a new contract (Trigger BR-02 will check if step 2 freed the student)
    INSERT INTO contracts (student_id, room_id, start_date, status)
    VALUES (p_student_id, p_new_room_id, CURDATE(), 'active');

    CALL sp_add_audit_log(USER(), 'sp_transfer_room', CONCAT('Transferred student ', p_student_id, ' to room ', p_new_room_id), 'SUCCESS', NULL);
    COMMIT;
END //

DELIMITER ;

-- 3. Procedure: sp_generate_monthly_invoices

DELIMITER //

DROP PROCEDURE IF EXISTS sp_generate_monthly_invoices //

CREATE PROCEDURE sp_generate_monthly_invoices(
    IN p_room_id INT,
    IN p_month DATE
)
BEGIN
    DECLARE v_room_fee DECIMAL(12,2);
	
    -- audit_log handler added to financial transaction
    DECLARE v_sqlstate VARCHAR(5);
    DECLARE v_message TEXT;
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
		GET DIAGNOSTICS CONDITION 1
			v_sqlstate = RETURNED_SQLSTATE,
            v_message = MESSAGE_TEXT;
		CALL sp_add_audit_log(USER(), 'sp_generate_monthly_invoices', v_message, 'FAILED', v_sqlstate);
        
        ROLLBACK;
        RESIGNAL;
	END;
    
    START TRANSACTION;
    
    -- Get room price
    SELECT base_price INTO v_room_fee
    FROM rooms
    WHERE room_id = p_room_id;

    -- Insert or update (IDEMPOTENT)
    INSERT INTO invoices (
        room_id, month, room_fee,
        electric_fee, water_fee, service_fee,
        total_amount, due_date, paid_status
    )
    VALUES (
        p_room_id,
        p_month,
        v_room_fee,
        0, 0, 0,
        v_room_fee,
        DATE_ADD(p_month, INTERVAL 15 DAY),
        'unpaid'
    )
    ON DUPLICATE KEY UPDATE
        room_fee = VALUES(room_fee),
        total_amount = VALUES(total_amount),
        due_date = VALUES(due_date);

    CALL sp_add_audit_log(USER(), 'sp_generate_monthly_invoices', CONCAT('Generated monthly invoice for room ', p_room_id, ' for month ', p_month), 'SUCCESS', NULL);
	COMMIT;
END //

DELIMITER ;