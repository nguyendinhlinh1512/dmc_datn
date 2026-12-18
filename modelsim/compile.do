if {![file exists rtl/top.v]} {
    error "Hay cd toi thu muc goc cua goi ma nguon (thu muc chua rtl/ va tb/) roi chay lai"
}
catch {quit -sim}
if {![file exists work]} { vlib work }
eval vlog -work work [glob rtl/*.v]
eval vlog -work work [glob tb/*.v]
