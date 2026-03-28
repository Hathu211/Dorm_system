CREATE OR REPLACE VIEW vw_overdue_debtors AS
SELECT 
    s.student_id,
    s.student_code,
    CONCAT(s.first_name, ' ', s.last_name) AS student_name,
    r.room_id,
    i.month,
    i.total_amount AS debt_amount, -- số tiền nợ 
    i.due_date,
    DATEDIFF(CURDATE(), i.due_date) AS days_overdue -- số ngày quá hạn
FROM invoices i
JOIN rooms r ON r.room_id = i.room_id
JOIN contracts c ON c.room_id = r.room_id  -- Nối hóa đơn phòng với hợp đồng
JOIN students s ON s.student_id = c.student_id -- Lấy sinh viên từ hợp đồng
WHERE i.paid_status = 'unpaid' 
  AND i.due_date < CURDATE()
  AND c.status = 'active'; -- Chỉ lấy sinh viên đang ở (hợp đồng active)