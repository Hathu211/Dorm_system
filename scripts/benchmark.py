import sys
import os
import time
import random
import csv
import concurrent.futures
from datetime import datetime, date

# Import helpers từ backend
sys.path.append(os.path.abspath(os.path.join(os.path.dirname(__file__), '..')))
from backend.db_helper import get_master_connection, get_slave_connection

# BIẾN TOÀN CỤC CHO WRITE WORKLOAD 
STUDENT_IDS = []
ROOM_IDS = []

def fetch_initial_data():
    """Lấy danh sách ID để làm tham số cho Write Workload (sp_transfer_room)"""
    global STUDENT_IDS, ROOM_IDS
    print("Đang khởi tạo dữ liệu cho Benchmark...")
    conn = get_slave_connection()
    try:
        with conn.cursor() as cursor:
            cursor.execute("SELECT student_id FROM students LIMIT 1000;")
            STUDENT_IDS = [row['student_id'] for row in cursor.fetchall()]
            
            cursor.execute("SELECT room_id FROM rooms LIMIT 100;")
            ROOM_IDS = [row['room_id'] for row in cursor.fetchall()]
    except Exception as e:
        print(f"Lỗi khi lấy dữ liệu ban đầu: {e}")
    finally:
        conn.close()

# ĐỊNH NGHĨA CÁC WORKLOAD 

def read_workload(stop_event):
    """READ Workload: Chạy vào SLAVE. Giả lập báo cáo nợ quá hạn."""
    records = []
    conn = get_slave_connection()
    
    try:
        while not stop_event.is_set():
            start_time = time.time()
            timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
            status = 'SUCCESS'
            try:
                with conn.cursor() as cursor:
                    # Truy vấn view như được định nghĩa trong benchmark-scenario.md
                    cursor.execute("SELECT * FROM vw_overdue_debtors ORDER BY days_overdue DESC LIMIT 200;")
                    cursor.fetchall()
            except Exception as e:
                status = 'FAILED'
            finally:
                latency = time.time() - start_time
                records.append({
                    'timestamp': timestamp,
                    'request_type': 'READ_overdue_view',
                    'latency_ms': round(latency * 1000, 2),
                    'status': status
                })
    finally:
        conn.close()
        
    return records

def write_workload(stop_event):
    """WRITE Workload: Chạy vào MASTER. Giả lập transaction sp_transfer_room hoặc ghi Audit."""
    records = []
    conn = get_master_connection()
    
    try:
        while not stop_event.is_set():
            start_time = time.time()
            timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
            status = 'SUCCESS'
            try:
                with conn.cursor() as cursor:
                    if STUDENT_IDS and ROOM_IDS:
                        # Transaction theo narrative: Chuyển phòng
                        stu_id = random.choice(STUDENT_IDS)
                        room_id = random.choice(ROOM_IDS)
                        eff_date = date.today()
                        cursor.callproc('sp_transfer_room', (stu_id, room_id, eff_date))
                    else:
                        # Fallback nếu không có data thực: Chỉ ghi log vào audit_log để tạo load viết
                        cursor.execute("INSERT INTO audit_log (actor, action, detail) VALUES ('benchmark', 'WRITE', 'test load');")
                conn.commit()
                # Cố tình giả lập user thao tác chậm một chút để tránh overload hoàn toàn Database (tuỳ chọn)
                time.sleep(0.01) 
            except Exception:
                # Các lỗi do Hết chỗ, Sinh viên đã có phòng... sẽ nhảy vào đây và Rollback
                conn.rollback()
                status = 'ROLLBACK_OK' # Nghiệp vụ lỗi nhưng Transaction DB vẫn chịu tải bình thường
            finally:
                latency = time.time() - start_time
                records.append({
                    'timestamp': timestamp,
                    'request_type': 'WRITE_sp_transfer_room' if STUDENT_IDS else 'WRITE_audit_log',
                    'latency_ms': round(latency * 1000, 2),
                    'status': status
                })
    finally:
        conn.close()
        
    return records

# BỘ MÁY RUNNER

class StopEvent:
    def __init__(self):
        self.flag = False
    def set(self):
        self.flag = True
    def is_set(self):
        return self.flag

def run_scenario(scenario_name, duration_sec, read_threads, write_threads):
    print(f"\n[{scenario_name}] - Bắt đầu chạy trong {duration_sec} giây...")
    print(f"VUs: {read_threads} READ (Slave) | {write_threads} WRITE (Master)")
    
    stop_event = StopEvent()
    
    read_futures = []
    write_futures = []
    
    with concurrent.futures.ThreadPoolExecutor(max_workers=read_threads + write_threads) as executor:
        for _ in range(read_threads):
            read_futures.append(executor.submit(read_workload, stop_event))
            
        for _ in range(write_threads):
            write_futures.append(executor.submit(write_workload, stop_event))
            
        # Chờ thời gian benchmark kết thúc
        time.sleep(duration_sec)
        stop_event.set() # Phát cờ dừng
        
    all_records = []
    
    for f in read_futures:
        all_records.extend(f.result())
        
    for f in write_futures:
        all_records.extend(f.result())

    return all_records, calculate_metrics(scenario_name, duration_sec, all_records)

def calculate_metrics(scenario_name, duration, records):
    read_reqs = [r for r in records if r['request_type'].startswith('READ')]
    write_reqs = [r for r in records if r['request_type'].startswith('WRITE')]
    
    read_lats = sorted([r['latency_ms'] / 1000 for r in read_reqs]) # Chuyển về giây để tính tương thích với hàm cũ
    write_lats = sorted([r['latency_ms'] / 1000 for r in write_reqs])
    
    read_errs = len([r for r in records if r['request_type'].startswith('READ') and r['status'] == 'FAILED'])
    write_errs = len([r for r in records if r['request_type'].startswith('WRITE') and r['status'] == 'FAILED'])
    metrics = {
        "Scenario": scenario_name,
        "Duration(s)": duration,
        "Total_Read_Req": len(read_lats),
        "Total_Write_Req": len(write_lats),
        "Read_RPS": len(read_lats) / duration if duration else 0,
        "Write_RPS": len(write_lats) / duration if duration else 0,
        "Read_Errors": read_errs,
        "Read_Avg_ms": 0,
        "Read_P90_ms": 0,
        "Read_P95_ms": 0,
    }
    
    if read_lats:
        read_lats.sort()
        metrics["Read_Avg_ms"] = (sum(read_lats) / len(read_lats)) * 1000
        metrics["Read_P90_ms"] = read_lats[int(len(read_lats) * 0.90)] * 1000
        metrics["Read_P95_ms"] = read_lats[int(len(read_lats) * 0.95)] * 1000
        
    print(f" -> Kết quả {scenario_name}:")
    print(f"    READ  | RPS: {metrics['Read_RPS']:.2f} | P90 Latency: {metrics['Read_P90_ms']:.2f} ms | P95 Latency: {metrics['Read_P95_ms']:.2f} ms | Lỗi: {metrics['Read_Errors']}")
    print(f"    WRITE | RPS: {metrics['Write_RPS']:.2f} | Tổng request: {metrics['Total_Write_Req']}")
    return metrics

# MAIN EXECUTOR

def main():
    fetch_initial_data()
    
    if not STUDENT_IDS or not ROOM_IDS:
        print("Cảnh báo: Không có dữ liệu Student/Room. Benchmark Write sẽ fallback về dạng Query ảo.")
        return

    duration = 10 # Để 30s-60s tuỳ sức mạnh máy tính
    results = []
    all_raw_data = [] # Chứa chi tiết request
    
    # 1. Baseline: Chỉ READ (Không có load WRITE)
    recs, res = run_scenario("Baseline (READ Only)", duration_sec=duration, read_threads=2, write_threads=0)
    all_raw_data.extend(recs)
    results.append(res)
    
    time.sleep(5) # Cooldown Database
    
    # 2. Mixed Load: Tương đối nặng
    recs, res = run_scenario("Mixed (READ + WRITE)", duration_sec=duration, read_threads=4, write_threads=2)
    all_raw_data.extend(recs)
    results.append(res)
    
    time.sleep(5) # Cooldown Database
    
    # 3. Stress Load: Ép tải Master cao hơn
    recs, res = run_scenario("Stress (High Contention)", duration_sec=duration, read_threads=6, write_threads=4)
    all_raw_data.extend(recs)
    results.append(res)

    # Xuất ra file CSV (Tạo folder results/ nếu chưa có)
    results_dir = os.path.join(os.path.dirname(__file__), '..', 'results')
    os.makedirs(results_dir, exist_ok=True)
    summary_path = os.path.join(results_dir, 'benchmark_metrics_summary.csv')
    raw_path = os.path.join(results_dir, 'benchmark_metrics_raw.csv')
    
    # Xuất Summary Data (giống như cũ)
    headers = ["Scenario", "Duration(s)", "Total_Read_Req", "Total_Write_Req", 
               "Read_RPS", "Write_RPS", "Read_Errors", "Read_Avg_ms", "Read_P90_ms", "Read_P95_ms"]
    
    with open(summary_path, 'w', newline='', encoding='utf-8') as f:
        writer = csv.DictWriter(f, fieldnames=headers)
        writer.writeheader()
        for r in results:
            writer.writerow({k: round(v, 2) if isinstance(v, float) else v for k, v in r.items()})
            
    # Xuất Raw Data theo đúng DoD (timestamp, loại request, latency, status)
    raw_headers = ["timestamp", "request_type", "latency_ms", "status"]
    with open(raw_path, 'w', newline='', encoding='utf-8') as f:
        writer = csv.DictWriter(f, fieldnames=raw_headers)
        writer.writeheader()
        for rec in reversed(all_raw_data): # Lấy mấy cái request mới nhất chạy cuối cùng cho nó cập nhật thời gian đẹp
            writer.writerow(rec)
            
    print(f"\n[DONE] Hoàn tất Benchmark.")
    print(f" -> File tổng hợp (Summary): {summary_path}")
    print(f" -> File dữ liệu thô (Raw log): {raw_path}")

if __name__ == "__main__":
    main()