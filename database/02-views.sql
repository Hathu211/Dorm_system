create view vw_overdue_debtors as 
select 
   s.student id,
   s.student code,
   concat(first_name, ' ', last_name) as student_name, -- họ tên đầy đủ
   r.room_id,
   i.month, -- tháng nợ
   i.total_amount as debt_amount, -- số tiền nợ
   i.due_date,
   datediff(current_date, i.due_date) as days_overdue -- số ngày quá hạn
from invoices i
join rooms r on r.room_id = i.room_id -- gắn với invoices theo room id
join students s on s.student_id = r.student_id -- gắn với students theo student id
join contrasts c on r.room_id = c.room_id -- gắn với contrasts theo room id
where i.status = 'unpaid' -- chỉ lấy những hóa đơn chưa thanh toán
and i.due_date < curdate() -- chỉ lấy những hóa đơn đã quá hạn
and c.status = 'active'; -- chỉ lấy những hợp đồng đang hoạt động