USE dormitory_management;

-- 1. Thêm Students
INSERT INTO students (student_code, student_id, first_name, last_name, gender, email) VALUES 
('SV001', 1, 'Nguyen Van', 'A', 'M', 'sv001@vnu.edu.vn'),
('SV002', 2, 'Tran Thi', 'B', 'F', 'sv002@vnu.edu.vn'),
('SV003', 3, 'Le Van', 'C', 'M', 'sv003@vnu.edu.vn');

-- 2. Thêm Rooms
INSERT INTO rooms (room_id, capacity, current_occupancy, base_price, status) VALUES 
(1, 4, 0, 500000.00, 'available'),
(2, 4, 0, 500000.00, 'available'),
(3, 2, 0, 800000.00, 'available');

-- 3. Thêm Contracts
INSERT INTO contracts (student_id, room_id, start_date, status) VALUES 
(1, 1, '2026-03-01', 'active'),
(2, 2, '2026-03-01', 'active'),
(3, 3, '2026-03-15', 'cancelled');

-- 4. Thêm Invoices (Để test View vw_overdue_debtors)
-- Lưu ý: Quy ước DL-04 là tháng lưu dạng YYYY-MM-01
INSERT INTO invoices (room_id, month, total_amount, due_date, paid_status) VALUES 
(1, '2026-03-01', 650000.00, '2026-03-10', 'unpaid'), -- Quá hạn (Để test View)
(2, '2026-03-01', 600000.00, '2026-04-10', 'unpaid'); -- Chưa quá hạn

SELECT * FROM vw_overdue_debtors; -- xem kết quả view nợ quá hạn

-- Test Trigger --
-- Trigger sẽ tự động cập nhật current_occupancy khi thêm hoặc cập nhật hợp đồng --
-- 1. Thêm hợp đồng mới (SV001 vào phòng 1) - Trigger sẽ tăng current_occupancy của phòng 1 lên 1
INSERT INTO contracts (student_id, room_id, status) VALUES (1, 1, 'active');
SELECT * FROM rooms WHERE room_id = 1; -- Kiểm tra current_occupancy
-- 2. Cập nhật hợp đồng (SV001 chuyển sang phòng 2) - Trigger sẽ giảm current_occupancy của phòng 1 và tăng của phòng 2
UPDATE contracts SET room_id = 2 WHERE student_id = 1 AND status = 'active';
SELECT * FROM rooms WHERE room_id = 2; -- Kiểm tra current_occupancy
-- 3. Cập nhật hợp đồng (SV002 hủy hợp đồng) - Trigger sẽ giảm current_occupancy của phòng 2 --
UPDATE contracts SET status = 'cancelled' WHERE student_id = 2 AND status = 'active';
SELECT * FROM rooms WHERE room_id = 2; -- Kiểm tra current_occupancy