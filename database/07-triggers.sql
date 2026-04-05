USE dormitory_management;

DROP TRIGGER IF EXISTS trg_contracts_after_insert;
DROP TRIGGER IF EXISTS trg_contracts_after_update;
DROP TRIGGER IF EXISTS trg_contracts_after_delete;

DELIMITER //

-- 1. Trigger after INSERT on contracts (Support Test Case 6: Trigger occupancy & status)
CREATE TRIGGER trg_contracts_after_insert
AFTER INSERT ON contracts
FOR EACH ROW
BEGIN
    IF LOWER(NEW.status) = 'active' THEN
        UPDATE rooms 
        SET current_occupancy = current_occupancy + 1,
            status = IF((current_occupancy + 1) >= capacity, 'full', 'available')
        WHERE room_id = NEW.room_id;
        
        CALL sp_add_audit_log(USER(), 'INSERT_CONTRACT', 
            CONCAT('Student ', NEW.student_id, ' assigned to room ', NEW.room_id), 'SUCCESS');
    END IF;
END //

-- 2. Trigger after Update on contracts (support test case 2: new room is available, change room successfully. test case 6: update contract to end it, occupancy should decrease and room status should update)
CREATE TRIGGER trg_contracts_after_update
AFTER UPDATE ON contracts
FOR EACH ROW
BEGIN
    -- case A: activate contract 
    IF LOWER(OLD.status) <> 'active' AND LOWER(NEW.status) = 'active' THEN
        UPDATE rooms 
        SET current_occupancy = current_occupancy + 1,
            status = IF((current_occupancy) >= capacity, 'full', 'available')
        WHERE room_id = NEW.room_id;
        CALL sp_add_audit_log(USER(), 'ACTIVATE_CONTRACT', CONCAT('Contract ', NEW.contract_id, ' activated'), 'SUCCESS');
    
    -- case B: end contract (Always set to available)
    ELSEIF LOWER(OLD.status) = 'active' AND LOWER(NEW.status) <> 'active' THEN
        UPDATE rooms 
        SET current_occupancy = GREATEST(current_occupancy - 1, 0),
            status = 'available'
        WHERE room_id = OLD.room_id;
        CALL sp_add_audit_log(USER(), 'DEACTIVATE_CONTRACT', CONCAT('Contract ', OLD.contract_id, ' ended'), 'SUCCESS');

    -- case C: Change room while contract is active (Test Case 2: change room successfully)
    ELSEIF LOWER(OLD.status) = 'active' AND LOWER(NEW.status) = 'active' AND OLD.room_id <> NEW.room_id THEN
        -- decrease old room occupancy
        UPDATE rooms SET current_occupancy = GREATEST(current_occupancy - 1, 0), status = 'available' WHERE room_id = OLD.room_id;
        -- increase new room occupancy
        UPDATE rooms 
        SET current_occupancy = current_occupancy + 1,
            status = IF((current_occupancy + 1) >= capacity, 'full', 'available')
        WHERE room_id = NEW.room_id;
        
        CALL sp_add_audit_log(USER(), 'TRANSFER_ROOM', CONCAT('Student ', NEW.student_id, ' moved to ', NEW.room_id), 'SUCCESS');
    END IF;
END //

-- 3. Trigger after DELETE on contracts (Test Case 6 - incorrectly deleting a contract)
CREATE TRIGGER trg_contracts_after_delete
AFTER DELETE ON contracts
FOR EACH ROW
BEGIN
    -- Only update occupancy if the deleted contract was active
    IF LOWER(OLD.status) = 'active' THEN
        UPDATE rooms 
        SET current_occupancy = GREATEST(current_occupancy - 1, 0),
        status = 'available'
        WHERE room_id = OLD.room_id;    

        call sp_add_audit_log(USER(), 'DELETE_CONTRACT', CONCAT('Active contract ', OLD.contract_id, ' deleted. Occupancy restored.'), 'WARNING');
	end if;
END //

DELIMITER ;