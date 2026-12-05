// =============================================================================
// tb_forwarding.sv - Banco de pruebas de la unidad de forwarding
//
// 1. Las ocho filas de la tabla de la seccion 6 de la guia, para el operando A
//    y otra vez para el B (la misma tabla, intercambiando rs1E por rs2E).
// 2. Los dos operandos a la vez con registros DISTINTOS: que ninguno arrastre
//    al otro (el error de implementar solo ForwardAE).
// 3. Un barrido pseudoaleatorio de 60000 combinaciones contra un modelo escrito
//    aparte, en otro estilo (funcion con prioridad explicita).
// =============================================================================
`timescale 1ns/1ps

module tb_forwarding;

    logic [4:0] rs1_e, rs2_e, rd_m, rd_w;
    logic       reg_write_m, reg_write_w;
    logic [1:0] forward_a_e, forward_b_e;

    int pruebas;
    int errores;

    forwarding_unit dut (
        .rs1_e(rs1_e), .rs2_e(rs2_e), .rd_m(rd_m), .rd_w(rd_w),
        .reg_write_m(reg_write_m), .reg_write_w(reg_write_w),
        .forward_a_e(forward_a_e), .forward_b_e(forward_b_e)
    );

    // modelo de referencia, independiente del modulo
    function automatic logic [1:0] modelo(input logic [4:0] rs, input logic [4:0] rdm, input logic rwm,
                                          input logic [4:0] rdw, input logic rww);
        logic [1:0] r;
        r = 2'b00;
        if (rs != 5'd0) begin
            if (rww && rs == rdw) r = 2'b01;      // la de dos por delante
            if (rwm && rs == rdm) r = 2'b10;      // la mas cercana pisa a la anterior
        end
        return r;
    endfunction

    task automatic comprobar(input string nota, input logic [1:0] obtenido, input logic [1:0] esperado);
        pruebas = pruebas + 1;
        if (obtenido !== esperado) begin
            errores = errores + 1;
            $display("  FALLO %-46s obtenido=%b  esperado=%b", nota, obtenido, esperado);
        end
    endtask

    // una fila de la tabla: se prueba por A (rs2 = 20, que no coincide con nada)
    // y por B (rs1 = 20)
    task automatic fila(input string nota,
                        input logic [4:0] rs, input logic [4:0] rdm, input logic rwm,
                        input logic [4:0] rdw, input logic rww, input logic [1:0] salida);
        rd_m = rdm; reg_write_m = rwm; rd_w = rdw; reg_write_w = rww;
        rs1_e = rs;  rs2_e = 5'd20; #1;
        comprobar({"A: ", nota}, forward_a_e, salida);
        rs1_e = 5'd20; rs2_e = rs;  #1;
        comprobar({"B: ", nota}, forward_b_e, salida);
    endtask

    int i;
    logic [31:0] r;

    initial begin
        pruebas = 0;
        errores = 0;

        // ---- la tabla de la seccion 6 (RSE RDM REGWRITEM RDW REGWRITEW -> SALIDA) ----
        fila("nadie escribe ese registro",           5'd5,  5'd7,  1'b1, 5'd8, 1'b1, 2'b00);
        fila("la de delante escribe x5",             5'd5,  5'd5,  1'b1, 5'd8, 1'b1, 2'b10);
        fila("la de dos por delante escribe x5",     5'd5,  5'd7,  1'b1, 5'd5, 1'b1, 2'b01);
        fila("las dos: gana la mas cercana",         5'd5,  5'd5,  1'b1, 5'd5, 1'b1, 2'b10);
        fila("coincide pero no escribe (un sw)",     5'd5,  5'd5,  1'b0, 5'd8, 1'b1, 2'b00);
        fila("coincide pero no escribe (un branch)", 5'd5,  5'd7,  1'b1, 5'd5, 1'b0, 2'b00);
        fila("el operando es x0: nunca se adelanta", 5'd0,  5'd0,  1'b1, 5'd0, 1'b1, 2'b00);
        fila("x31: se comparan los cinco bits",      5'd31, 5'd31, 1'b1, 5'd8, 1'b1, 2'b10);

        // ---- detalles que la tabla no cubre -----------------------------------
        fila("x0 y solo MEM/WB escribe x0",          5'd0,  5'd3,  1'b1, 5'd0, 1'b1, 2'b00);
        fila("coinciden las dos pero ninguna escribe", 5'd9, 5'd9, 1'b0, 5'd9, 1'b0, 2'b00);
        fila("delante no escribe, dos por delante si", 5'd9, 5'd9, 1'b0, 5'd9, 1'b1, 2'b01);
        fila("x30 contra x31 (cinco bits, no cuatro)", 5'd30, 5'd31, 1'b1, 5'd14, 1'b1, 2'b00);
        fila("x16 contra x0 (el bit alto cuenta)",   5'd16, 5'd0,  1'b1, 5'd0, 1'b1, 2'b00);

        // ---- los dos operandos a la vez, con registros distintos --------------
        rs1_e = 5'd5; rs2_e = 5'd6; rd_m = 5'd5; rd_w = 5'd6; reg_write_m = 1'b1; reg_write_w = 1'b1; #1;
        comprobar("A de EX/MEM y B de MEM/WB a la vez (A)", forward_a_e, 2'b10);
        comprobar("A de EX/MEM y B de MEM/WB a la vez (B)", forward_b_e, 2'b01);
        rd_m = 5'd6; rd_w = 5'd5; #1;
        comprobar("A de MEM/WB y B de EX/MEM a la vez (A)", forward_a_e, 2'b01);
        comprobar("A de MEM/WB y B de EX/MEM a la vez (B)", forward_b_e, 2'b10);
        rs1_e = 5'd7; rs2_e = 5'd6; rd_m = 5'd6; rd_w = 5'd9; #1;
        comprobar("solo B depende: A debe ser 00",          forward_a_e, 2'b00);
        comprobar("solo B depende: B debe ser 10",          forward_b_e, 2'b10);
        rs1_e = 5'd6; rs2_e = 5'd7; #1;
        comprobar("solo A depende: A debe ser 10",          forward_a_e, 2'b10);
        comprobar("solo A depende: B debe ser 00",          forward_b_e, 2'b00);

        // ---- barrido pseudoaleatorio contra el modelo -------------------------
        // pocos registros distintos (0..7 y 31) para que las coincidencias sean frecuentes
        for (i = 0; i < 60000; i = i + 1) begin
            r = $urandom;
            rs1_e = (r[2:0] == 3'd7) ? 5'd31 : {2'b00, r[2:0]};
            rs2_e = (r[5:3] == 3'd7) ? 5'd31 : {2'b00, r[5:3]};
            rd_m  = (r[8:6] == 3'd7) ? 5'd31 : {2'b00, r[8:6]};
            rd_w  = (r[11:9] == 3'd7) ? 5'd31 : {2'b00, r[11:9]};
            reg_write_m = r[12];
            reg_write_w = r[13];
            #1;
            comprobar("barrido: operando A", forward_a_e, modelo(rs1_e, rd_m, reg_write_m, rd_w, reg_write_w));
            comprobar("barrido: operando B", forward_b_e, modelo(rs2_e, rd_m, reg_write_m, rd_w, reg_write_w));
        end

        $display("--------------------------------------------------");
        $display("pruebas: %0d    errores: %0d", pruebas, errores);
        if (errores == 0) $display("tb_forwarding: PASS");
        else              $display("tb_forwarding: FAIL");
        $display("--------------------------------------------------");
        $finish;
    end

endmodule
