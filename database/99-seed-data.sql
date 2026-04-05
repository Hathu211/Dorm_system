USE dormitory_management;
-- Part 1: Clear existing data 
-- Clear existing data
SET FOREIGN_KEY_CHECKS = 0;
TRUNCATE TABLE invoices;
TRUNCATE TABLE meter_readings;
TRUNCATE TABLE contracts;
TRUNCATE TABLE students;
TRUNCATE TABLE rooms;
TRUNCATE TABLE audit_log;
SET FOREIGN_KEY_CHECKS = 1;

-- Part 2: Mock data for testing views of overdue debtors
-- Insert data
-- Insert a student, a room, a contract, and an unpaid invoice to test the view for overdue debtors
INSERT IGNORE INTO students (student_id, student_code, first_name, last_name, gender, email) 
VALUES (1, 'SV001', 'Nguyen Van', 'A', 'M', 'sv001@vnu.edu.vn');

INSERT IGNORE INTO rooms (room_id, capacity, current_occupancy, base_price, status) 
VALUES (1, 4, 0, 500000.00, 'available');

INSERT INTO contracts (student_id, room_id, start_date, status) 
VALUES (1, 1, '2026-03-01', 'active');

INSERT INTO invoices (room_id, month, total_amount, due_date, paid_status) 
VALUES (1, '2026-03-01', 650000.00, '2026-03-10', 'unpaid');

-- Test Views

-- Case 1:Students left the dormitory but still have overdue invoices
-- Update the contract to ended and check if the student still appears in the overdue debtors view
UPDATE contracts
SET STATUS = 'ended', end_date = '2026-03-20' 
WHERE student_id = 1;
-- Result: The student should still appear in the overdue debtors view for the month of 03/2026 since they had an active contract during that month and the invoice is unpaid
SELECT * FROM vw_overdue_debtors WHERE student_id = 1;


-- Case 2: New student added to the same room but with a later contract start date, should not appear in the overdue debtors view for the month of 03/2026
-- Add a new student and contract for the same room starting in April 2026, then check the overdue debtors view for March 2026
INSERT INTO students (student_id, student_code, first_name, last_name, gender, email) 
VALUES (4, 'SV004', 'Le Thi', 'D', 'F', 'sv004@vnu.edu.vn');
INSERT INTO contracts (student_id, room_id, start_date, status) 
VALUES (4, 1, '2026-04-01', 'active');
-- Result: The new student should not appear in the overdue debtors view for March 2026 since their contract starts in April
SELECT * FROM vw_overdue_debtors WHERE room_id = 1 AND month = '2026-03-01';


-- Case 3: Update the contract back to active and check if the student appears again in the overdue debtors view
UPDATE contracts 
SET status = 'active', end_date = NULL WHERE student_id = 1;
-- Result: The student should appear again in the overdue debtors view for March 2026 since their contract is active again and the invoice is still unpaid
SELECT * FROM vw_overdue_debtors WHERE student_id = 1;

-- Part 3: Mock data for testing procedures related to room occupancy and contract management

INSERT IGNORE INTO students (student_id, student_code, last_name, first_name, email)
VALUES 
(1, 'SV001', 'Nguyen', 'Van A', 'a@gmail.com'),
(2, 'SV002', 'Nguyen', 'Van B', 'b@gmail.com'),
(3, 'SV003', 'Nguyen', 'Van C', 'c@gmail.com'),
(5, 'SV005', 'Nguyen', 'Van E', 'e@gmail.com');

INSERT IGNORE INTO rooms (room_id, capacity, current_occupancy, base_price, status)
VALUES (101, 2, 0, 0.00, 'available');

-- Add 1 people
INSERT IGNORE INTO contracts (student_id, room_id, start_date, status)
VALUES (1, 101, CURDATE(), 'active');

-- Full 2 people
INSERT IGNORE INTO contracts (student_id, room_id, start_date, status)
VALUES (2, 101, CURDATE(), 'active');

-- Invalid (occupancy > capacity, room full)
INSERT IGNORE INTO contracts (student_id, room_id, start_date, status)
VALUES (3, 101, CURDATE(), 'active');

SELECT * FROM rooms;

-- Test active contact
INSERT IGNORE INTO rooms (room_id, capacity, current_occupancy, base_price, status)
VALUES (102, 2, 0, 0.00, 'available');

-- Test result: student already has an active account
INSERT IGNORE INTO contracts (student_id, room_id, start_date, status)
VALUES (1, 102, CURDATE(), 'active');

-- Terminate/end contract
UPDATE contracts
SET status = 'ended'
WHERE student_id = 2 AND room_id = 101 AND status = 'active';

-- Room 101 has only 1 person
SELECT * FROM rooms;

-- Valid add
INSERT IGNORE INTO contracts (student_id, room_id, start_date, status)
VALUES (3, 101, CURDATE(), 'active');

-- Test Procedure sp_transfer_rooms (2.5 constraint)
INSERT IGNORE INTO rooms (room_id, capacity, current_occupancy, base_price, status)
VALUES (103, 2, 0, 0.00, 'available');

UPDATE contracts
SET status = 'ended'
WHERE student_id = 1 AND room_id = 101 AND status = 'active';

INSERT IGNORE INTO contracts (student_id, room_id, start_date, status)
VALUES (3, 103, CURDATE(), 'active');

INSERT IGNORE INTO contracts (student_id, room_id, start_date, status)
VALUES (5, 103, CURDATE(), 'active');

-- Test: Room is full or exceeds capacity
CALL sp_transfer_room(1, 103);

-- Part 4: Testing Triggers for Room Occupancy and Audit Log --
-- 1. Clean old data for testing triggers
-- Should delete all old data to ensure the test cases for triggers are accurate and not affected by previous data
SET FOREIGN_KEY_CHECKS = 0;
TRUNCATE TABLE contracts;
TRUNCATE TABLE rooms;
TRUNCATE TABLE students;
TRUNCATE TABLE audit_log;
DELETE FROM rooms WHERE room_id IN (101, 102, 103, 201, 301, 999);
SET FOREIGN_KEY_CHECKS = 1;
-- 2. Set up initial data for testing triggers
-- create rooms for test case 1, 2, 4, 6
insert into rooms (room_id, capacity, current_occupancy, status) VALUES
(101, 2, 0, 'available'), -- room a (test case 1, 2)
(102, 4, 0, 'available'), -- room b (test case 2, 4)
(103, 2, 0, 'available'), -- room c (test case 1)
(201, 2, 0, 'available'), -- room x (test case 5)
(301, 3, 0, 'available'), -- room t (test case 6)
(999, 2, 0, 'available');
-- create students
insert into students (student_id, student_code, first_name, last_name, email) VALUES
(1001, 'SV1001', 'Anh', 'Nguyen', 'anh@vnu.edu.vn'),
(1002, 'SV1002', 'Binh', 'Le', 'binh@vnu.edu.vn'),
(2001, 'SV1003', 'Cuong', 'Tran', 'cuong@vnu.edu.vn'),
(2002, 'SV2002', 'Dung', 'Pham', 'dung@vnu.edu.vn'),
(3001, 'SV3001', 'An', 'Dang', 'an@vnu.edu.vn'),
(3002, 'SV3002', 'Bao', 'Hoang', 'bao@vnu.edu.vn'),
(3003, 'SV3003', 'Chi', 'Vu', 'chi@vnu.edu.vn');
-- check present data
select * from students;
select * from rooms;

-- Test case 6: Trigger occupancy and status
-- add 3 contracts to room 301 (capacity 3)
insert into contracts (contract_id, student_id, room_id, start_date, status) VALUES
(5001, 3001, 301, '2026-03-01', 'active'),
(5002, 3002, 301, '2026-03-01', 'active'),
(5003, 3003, 301, '2026-03-01', 'active');
-- check occupancy and status of room 301, should be occupancy = 3, status = full
select * from contracts where room_id = 301;

-- ended contract of student 3003, occupancy should decrease to 2, status should update to available
update contracts set status = 'ended', end_date = '2026-03-20' where student_id = 3003 and status = 'active';
-- check occupancy and status of room 301, should be occupancy = 2, status = available
select * from contracts;

-- delete contract of SV3002 which is active, occupancy should decrease to 1, status should update to available
delete from contracts where student_id = 3002 and status = 'active';
-- check occupancy and status of room 301, should be occupancy = 1, status should update to available
select * from rooms where room_id = 301;

-- delete 1 contract of SV3003 which is already ended, occupancy should not change
delete from contracts where student_id = 3003 and status = 'ended';
select * from rooms where room_id = 301;

-- Test case 2: change room
-- set up SV1001 in room 101
-- Test case 2: change room & Check FULL status
insert into contracts (student_id, room_id, start_date, status) VALUES
(1001, 101, '2026-03-01', 'active');

-- change room to 102, occupancy of room 101 should decrease to 0 and status should update to available, occupancy of room 102 should increase to 1
update contracts set room_id = 102 where student_id = 1001 and status = 'active';
-- check occupancy and status of room 101 and 102, room 101 should be occupancy = 0, status = available, room 102 should be occupancy = 1, status = available
select 'Testcase 2: change room - room 101' as test, room_id, current_occupancy, status
from rooms where room_id = 101;
select 'Testcase 2: change room - room 102' as test, room_id, current_occupancy, status
from rooms where room_id = 102;

-- check audit_log for the above actions
select * from audit_log order by log_time desc limit 15;