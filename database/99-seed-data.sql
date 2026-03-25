USE dormitory_db;
-- Chạy lần lượt theo thứ tự: rooms -> students -> contracts -> invoices
-- 1. Thêm Sinh viên mẫu
INSERT INTO students (student_code, first_name, last_name) VALUES 
('SV001', 'Nguyen Van', 'A'),
('SV002', 'Tran Thi', 'B'),
('SV003', 'Le Van', 'C');

-- 2. Thêm Phòng mẫu
INSERT INTO rooms (building, capacity) VALUES 
('A1', 4),
('A1', 4),
('B2', 8);

-- 3. Thêm Hợp đồng mẫu (Trạng thái active)
INSERT INTO contracts (student_id, room_id, status) VALUES 
(1, 1, 'active'), -- SV001 ở phòng 1
(2, 2, 'active'), -- SV002 ở phòng 2
(3, 3, 'cancelled'); -- SV003 đã hủy (View sẽ không lấy người này)

-- 4. Thêm Hóa đơn mẫu (Để test View nợ quá hạn)
INSERT INTO invoices (room_id, month, total_amount, due_date, paid_status) VALUES 
-- Hóa đơn quá hạn (Sẽ hiện trong View)
(1, '2026-02-01', 500000.00, '2026-03-10', 'unpaid'), 
-- Hóa đơn chưa đến hạn (Có thể không hiện tùy CURDATE)
(2, '2026-03-01', 500000.00, '2026-04-10', 'unpaid'), 
-- Hóa đơn đã thanh toán (Không hiện trong View)
(1, '2026-01-01', 500000.00, '2026-02-10', 'paid');# DML: INSERT dữ liệu mẫu tách khỏi schema

SELECT * FROM vw_overdue_debtors;