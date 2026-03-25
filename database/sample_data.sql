-- Chạy trên MASTER 
USE dormitory_db;

-- 1. Tạo 1 SV mẫu [cite: 2]
INSERT INTO students (student_code, first_name, last_name, gender, email, phone) 
VALUES ('SV2026', 'The', 'He', 'M', 'thehe.uet@vnu.edu.vn', '0912345678');

-- 2. Tạo 1 phòng mẫu [cite: 3]
INSERT INTO rooms (building, capacity, base_price, status) 
VALUES ('B1', 4, 1200000.00, 'available');

-- 3. Tạo hợp đồng Active cho SV đó [cite: 4]
INSERT INTO contracts (student_id, room_id, start_date, status) 
VALUES (1, 1, '2026-01-01', 'active');

-- 4. Tạo hóa đơn CHƯA THANH TOÁN và QUÁ HẠN [cite: 6]
-- Giả sử hôm nay là 24/03/2026, ta đặt hạn chót là 10/03/2026
INSERT INTO invoices (room_id, month, room_fee, total_amount, due_date, paid_status) 
VALUES (1, '2026-03-01', 1200000.00, 1200000.00, '2026-03-10', 'unpaid');

-- 5. KIỂM TRA ( chạy lệnh này trên SLAVE để xem dữ liệu đã được đồng bộ chưa)
SELECT * FROM vw_overdue_debtors;