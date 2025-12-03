# Data Warehouse Architecture – Star Schema

## 1️⃣ Overview

Hệ thống được thiết kế theo **Star Schema** với **một bảng fact chính** và **ba bảng dimension cốt lõi**, phục vụ trực tiếp cho các yêu cầu BI:

- Tính tổng khối lượng giao dịch (USD) theo thời gian  
- Phân tích giao dịch đã hoàn thành (`COMPLETED`) theo cấp độ KYC  
- Tra cứu đúng `kyc_level` tại thời điểm giao dịch

### Pipeline Layers

**Bronze** Chuẩn hóa dữ liệu thô từ nguồn (`users`, `transactions`, `rates`)
**Silver** Enrich dữ liệu: tính `value_usd`, xác định `kyc_at_transaction`, theo dõi lịch sử KYC (SCD2) 
**Gold**   Fact & Dimensions chuẩn cho BI 


## 2️⃣ Star Schema – Text-Based Diagram

                     ┌─────────────────┐
                     │   dim_currency  │
                     │  (từ stg_rates) │
                     └─────────▲───────┘
                               │
                               │
┌───────────────┐        ┌─────┴─────────────┐       ┌─────────────────────┐
│   dim_users   │        │  fact_transactions│       │ dim_user_kyc_history│
│ (từ stg_users)│ ◄──────┤  (USD, status,    ├──────►│ (SCD2: effective    │
└───────────────┘        │   kyc_at_tx)      │       │   from/to KYC)      │
                         └───────────────────┘       └─────────────────────┘


## 3️⃣ Lí do chọn start schema

1. **Đơn giản & trực quan** – Một fact chính + vài dimension → Analyst/BI dễ hiểu.  
2. **Hiệu năng cao cho BI** – Aggregation theo ngày/tháng/quý, theo KYC level → join 1-2 dimension nhanh.  
3. **Đáp ứng nghiệp vụ chính** – Tra cứu KYC tại thời điểm giao dịch (SCD2), tính USD.  
4. **Dễ mở rộng** – Thêm dimension mới mà không thay đổi fact.  
5. **Chuẩn Kimball** – Fact chứa measure quan trọng, Dimension chứa thuộc tính mô tả/history.


## 4️⃣ Theo dõi lịch sử kyc_level

**Datasource** stg_users table: chỉ chứa dữ liệu kyc của user hiện tại
**Requirement** cần tạo 1 bảng historical chứa dữ liệu lịch sử kyc của user tại từng thời điểm 
--> Dùng SCD2, row update để lưu lịch sử từng kyc

**Bỏ qua phần lưu data hist initial, chỉ giải thích phần update or insert**
B1: Tạo cte source_data lưu toàn bộ latest data từ stg_users table

B2: Tạo cte new_records: chỉ chứa những record vừa được update or insert dựa trên `user_id is null` và `new.kyc_level <> old.kyc_level`

B3: Tạo cte closed_rows (update những records history): dựa theo `user_id và is_current từ table new_records` sẽ update `is_current = 0` và `effective_to = updated_at(từ new_records)`

B4: Tạo cte new_insert_rows: sẽ chứa data từ new_records, nhưng mỗi record sẽ được set `effective_to = null` và `is_current = 1` thể hiện trạng thái kyc hiện tại

B5: Tạo cte unchanged_rows: giữ lại toàn bộ history data không được update or insert bằng cách filter out data current những user_id vừa update or insert và có `is_current = 1`

B6: Merge 3 cte `unchanged_rows`(data hist không được update or insert), `new_insert_rows`(data vừa được insert hoặc update), `closed_rows`(update records history)

--> Tạo table `int_users_kyc_history` chứa toàn bộ dữ liệu lịch sử của user theo SCD2


## 5️⃣ Lựa chọn DWH:

Nếu triển khai thực tế cho dbt project, em sẽ chọn `Snowflake`

Lí do:
- Hiệu năng cao, scale-out tự động: Tốt cho queries BI, aggregation trên volume giao dịch lớn, mà không cần quản lý cluster thủ công.
- Tích hợp tốt với dbt: Snowflake có connector dbt mạnh, hỗ trợ incremental models, materializations, SCD2 dễ triển khai.
- Chi phí linh hoạt: Thanh toán theo compute + storage, dễ tối ưu khi chỉ chạy dbt hoặc BI dashboard.
- Support cho data types lớn & decimal precision: Decimal(38,10) dùng cho crypto/fiat chính xác.


## 6️⃣ Chiến lược Materialization:

Bronze Layer: Materialization view
- Dữ liệu thô, nhẹ, chỉ ép kiểu & rename cột → không cần lưu trữ lâu, dễ maintain

Silver Layer: 
`int_transactions_enriched & int_transactions_with_kyc` : Materialization incremental
    - KYC history → dùng incremental để cập nhật mới, tránh rebuild toàn bộ data
    - Volume giao dịch lớn → chỉ append mới hàng ngày, tiết kiệm compute & thời gian chạy dbt
`int_users_kyc_history`: Materialization table
    - Cần re-compute để update data cũ, insert new data để lưu toàn bộ hist data kyc của user ->   Không chọn incremental được vì em không có cách update data cũ 

Gold Layer:
`fact_transactions`:  Materialization incremental
    - Fact lớn, append hàng ngày, cần lưu trữ kết quả cho BI → incremental giảm thời gian chạy
`dim_table`: Materialization table
    - Dimension nhỏ, ổn định → table giữ cố định để join với fact nhanh


## 7️⃣ Orchestration (Lên lịch): 

Em sẽ chọn Airflow để Scheduler

Lí do:
- Airflow: linh hoạt, dễ mở rộng, có thể orchestration các nguồn khác ngoài dbt (ví dụ fetch raw data từ API).

`Bronze Layer`: 
Dependency: 
- Không có phụ thuộc nội bộ → có thể chạy parallel

`Silver Layer`:
- int_users_kyc_history phụ thuộc vào: stg_users (task 1)
- int_transactions_enriched phụ thuộc vào: stg_transactions + stg_rates (task 2)
- int_transactions_with_kyc phụ thuộc vào: int_transactions_enriched + int_users_kyc_history (task 3)
Dependency: Task 3 phải chạy sau Task 1 & Task 2, vì join dữ liệu KYC với transactions.

`Gold Layer`
Dependency: 
- Các dimension (dim_users, dim_user_kyc_history, dim_currency) có thể chạy parallel sau Silver layer.
- Fact_transactions phải chạy sau int_transactions_with_kyc và dimension SCD2 đã sẵn sàng.
