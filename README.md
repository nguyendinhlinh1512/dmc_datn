# Bộ điều khiển bộ nhớ tích hợp mã sửa lỗi DMC 32 bit trên FPGA

Mã nguồn và testbench của đồ án tốt nghiệp "Thiết kế bộ điều khiển bộ nhớ tích hợp mã sửa lỗi DMC 32 bit trên FPGA", Học viện Công nghệ Bưu chính Viễn thông, khoa Kỹ thuật điện tử 1. Nhóm thực hiện: Nguyễn Quang Trung, Nguyễn Đình Khánh Linh. Giảng viên hướng dẫn: TS. Lê Minh Tuấn.

Mã ma trận thập phân (Decimal Matrix Code, DMC) cho từ dữ liệu 32 bit gồm 20 bit dư ngang (H) và 16 bit dư dọc (V), tạo thành từ mã 68 bit. Bộ điều khiển là thiết bị tớ AHB-Lite, dùng chung một bộ mã hóa cho cả ghi và giải mã (kỹ thuật ERT). Bộ định vị lỗi có hai chế độ: chế độ 0 theo đúng thuật toán của bài báo gốc, chế độ 1 là bản cải tiến (kiểm tra lại bằng H và luật bù trừ, có tín hiệu báo lỗi không sửa được). Mã Hamming SEC-DED (39, 32) và cấu hình không mã hóa được đưa vào để so sánh.

## Cấu trúc thư mục

| Thư mục / tệp | Nội dung |
|---|---|
| `rtl/` | Mã RTL Verilog dùng để tổng hợp, module trên cùng là `top` |
| `tb/` | Testbench Verilog và vector mong đợi `vec_dmc.hex`, `vec_ham.hex` |
| `model/` | Mô hình tham chiếu Python (`dmc.py`, `dmc2.py`, `ham.py`) và `gen_vectors.py` sinh lại vector |
| `modelsim/` | Tệp `.do` cho ModelSim / Questa: chạy toàn bộ testbench và mở sẵn dạng sóng từng hình |
| `fmax/` | Module bao để đo riêng tốc độ và tài nguyên của bộ mã |
| `gowin/` | Ràng buộc chân (`top.cst`) và xung nhịp (`*.sdc`) cho Gowin EDA |
| `run_sim.sh`, `run_sim.bat` | Chạy toàn bộ mô phỏng bằng Icarus Verilog |
| `docs/` | Hướng dẫn đọc mã theo Chương 3 và ghi chú chi tiết |

Các module RTL: `dmc_mem_ctrl` (bộ điều khiển bộ nhớ), `dmc_encoder`, `dmc_decoder`, `syndrome_calc`, `error_locator`, `error_corrector`, `error_report`, `hamming_secded`, `ahb_tester` (thiết bị chủ kiểm thử tạo lỗi), `uart_report`, `uart_tx` và `top`.

## Chạy mô phỏng

Cần Icarus Verilog (`iverilog`, `vvp`) và Python 3. Luôn chạy từ thư mục gốc của kho, vì testbench đọc `tb/vec_*.hex` theo đường dẫn tương đối.

```sh
sh run_sim.sh            # toàn bộ, kể cả tb_top (lâu hơn)
sh run_sim.sh quick      # bỏ qua tb_top
sh run_sim.sh ctrl_m1    # chỉ một bài
```

Trên Windows dùng `run_sim.bat` với các tham số tương tự. Kết quả từng bài nằm trong `build/*.log`, cuối cùng in bảng tổng kết PASS / FAIL. Các bài: `enc`, `dec`, `ham`, `uart`, `ctrl_m0`, `ctrl_m1`, `ctrl_ham`, `ctrl_non`, `top_m0`, `top_m1`, `top_ham`, `top_non`.

Sinh lại vector từ mô hình Python (kết quả phải trùng byte với tệp đã có):

```sh
python3 model/gen_vectors.py
```

Chạy bằng ModelSim / Questa và lấy dạng sóng: xem `docs/ghi_chu_chi_tiet.txt` mục 2b.

## Tham số chính

| Tham số | Giá trị | Ý nghĩa |
|---|---|---|
| `ECC_TYPE` | 0 / 1 / 2 | DMC (mặc định) / Hamming SEC-DED / không mã hóa |
| `LOCATOR_MODE` | 0 / 1 | Thuật toán bài báo / bản cải tiến (mặc định) |
| `REPORT_EN` | 0 / 1 | Tạo khối báo vị trí bit lỗi (bản nạp lên bảng mạch dùng 1) |
| `TRIALS` | số nguyên | Số lần thử cho mỗi độ dài cụm lỗi ở chế độ tự động |
| `L_MAX` | 8 hoặc 16 | Độ dài cụm lỗi lớn nhất ở chế độ tự động (mặc định 16) |

Với `tb_dmc_mem_ctrl` và `tb_top`, đổi tham số bằng `IVFLAGS`, ví dụ `IVFLAGS="-Ptb_top.LOCATOR_MODE=0" sh run_sim.sh top_m0`.

## Tổng hợp trên Gowin

Thêm 12 tệp trong `rtl/` vào dự án, đặt `top` là module trên cùng, dùng `gowin/top.cst` và `gowin/timing.sdc` (xung nhịp 27 MHz). Không thêm `tb/` và `fmax/`. Thiết bị mục tiêu: GW1NR-9 (GW1NR-LV9QN88PC6/I5). Muốn đo riêng bộ mã, tạo dự án khác gồm `fmax/codec_fmax_top.v` và các tệp bộ mã, ràng buộc bằng `gowin/codec_fmax.sdc`.

## Kết quả mong đợi

Mọi testbench phải kết thúc bằng dòng `...: PASS`. Một số kết quả chuẩn khi tiêm cụm lỗi liên tiếp L bit tại vị trí ngẫu nhiên (tỉ lệ xấp xỉ):

* DMC, L ≤ 5: 100 % sửa đúng ở cả hai chế độ.
* DMC, L = 6 / 7 / 8: chế độ 0 có SDC 6,3 % / 16,1 % / 26,2 % và không có DET; chế độ 1 báo ERROR (DET) 3,2 % / 12,9 % / 23,0 % và không có SDC.
* Hamming: L = 1 sửa đúng 100 %, L = 2 phát hiện 100 %, L = 3 có 92 % SDC.
* Không mã hóa: 100 % SDC.

Chi tiết và các bảng đối chiếu nằm trong `docs/ghi_chu_chi_tiet.txt`.
