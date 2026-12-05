// =============================================================================
// forwarding_unit.sv - Unidad de forwarding (vive en EX)
//
// Combinacional pura: sin reloj, sin estado, sin datos. Solo ve NUMEROS DE
// REGISTRO y dos bits de control, y decide de donde sale cada operando de la ALU:
//
//     forward_*_e = 2'b00   del banco de registros (RD1E / RD2E)
//     forward_*_e = 2'b10   del registro EX/MEM    (distancia 1)
//     forward_*_e = 2'b01   del registro MEM/WB    (distancia 2)
//
// La regla: si el registro que voy a leer coincide con el que va a escribir una
// instruccion que llevo delante, tomo su valor de donde este; si coinciden las
// dos, gana la mas cercana (EX/MEM). Tres detalles que no se pueden omitir:
//
//   1. El registro fuente NO puede ser x0. Un nop (addi x0,x0,0) tiene rd = x0
//      y, sin esta condicion, adelantaria su resultado sobre cualquier lectura
//      de x0: x0 dejaria de valer cero.
//   2. La de delante tiene que ESCRIBIR de verdad (RegWrite). Un sw o un beq no
//      escriben registro, pero sus bits 11..7 (el "rd") son bits del inmediato.
//   3. El ORDEN de las comparaciones es la prioridad: EX/MEM antes que MEM/WB.
//
// ForwardBE es exactamente la misma logica cambiando rs1E por rs2E.
// =============================================================================
module forwarding_unit (
    input  logic [4:0] rs1_e,          // fuentes de la instruccion que esta en EX
    input  logic [4:0] rs2_e,
    input  logic [4:0] rd_m,           // destino de la que esta en MEM  (rdM)
    input  logic [4:0] rd_w,           // destino de la que esta en WB   (rdW)
    input  logic       reg_write_m,    // esa de MEM escribe de verdad un registro
    input  logic       reg_write_w,    // esa de WB  escribe de verdad un registro
    output logic [1:0] forward_a_e,
    output logic [1:0] forward_b_e
);

    // ---- operando A (rs1) ----------------------------------------------------
    always_comb begin
        forward_a_e = 2'b00;
        if      ((rs1_e != 5'd0) && reg_write_m && (rs1_e == rd_m)) forward_a_e = 2'b10;
        else if ((rs1_e != 5'd0) && reg_write_w && (rs1_e == rd_w)) forward_a_e = 2'b01;
    end

    // ---- operando B (rs2): la misma logica con rs2E -----------------------------
    always_comb begin
        forward_b_e = 2'b00;
        if      ((rs2_e != 5'd0) && reg_write_m && (rs2_e == rd_m)) forward_b_e = 2'b10;
        else if ((rs2_e != 5'd0) && reg_write_w && (rs2_e == rd_w)) forward_b_e = 2'b01;
    end

endmodule
