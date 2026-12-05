// =============================================================================
// tb_hazard.sv - Banco de pruebas de la unidad de deteccion de riesgos
//
// 1. Las ocho filas de la tabla de la seccion 12.
// 2. La prueba que NINGUN programa puede hacer: ResultSrcE = 11 (lui) con una
//    dependencia NO debe pedir parada. Comparar solo el bit 0 de ResultSrcE
//    pasa todos los programas (una parada de mas solo cuesta un ciclo) y solo
//    la delata esta prueba.
// 3. Las tres senales de parada/borrado van JUNTAS: cada una sin las otras
//    rompe el programa de una forma distinta.
// 4. Un barrido exhaustivo sobre rs1D, rs2D, rdE en 0..7, ResultSrcE y PCSrcE.
// =============================================================================
`timescale 1ns/1ps

module tb_hazard;

    logic [4:0] rs1_d, rs2_d, rd_e;
    logic [1:0] result_src_e;
    logic       pc_src_e;
    logic       stall_f, stall_d, flush_d, flush_e;

    int pruebas;
    int errores;

    hazard_unit dut (
        .rs1_d(rs1_d), .rs2_d(rs2_d), .rd_e(rd_e),
        .result_src_e(result_src_e), .pc_src_e(pc_src_e),
        .stall_f(stall_f), .stall_d(stall_d), .flush_d(flush_d), .flush_e(flush_e)
    );

    task automatic comprobar(input string nota, input logic obtenido, input logic esperado);
        pruebas = pruebas + 1;
        if (obtenido !== esperado) begin
            errores = errores + 1;
            $display("  FALLO %-52s obtenido=%b  esperado=%b", nota, obtenido, esperado);
        end
    endtask

    // una fila de la tabla: las cuatro salidas
    task automatic fila(input string nota,
                        input logic [4:0] a, input logic [4:0] b, input logic [4:0] c,
                        input logic [1:0] rs, input logic pcs,
                        input logic sf, input logic sd, input logic fd, input logic fe);
        rs1_d = a; rs2_d = b; rd_e = c; result_src_e = rs; pc_src_e = pcs; #1;
        comprobar({nota, " [StallF]"}, stall_f, sf);
        comprobar({nota, " [StallD]"}, stall_d, sd);
        comprobar({nota, " [FlushD]"}, flush_d, fd);
        comprobar({nota, " [FlushE]"}, flush_e, fe);
    endtask

    int a, b, c, s, p;
    logic lw, esp_sf, esp_sd, esp_fd, esp_fe;

    initial begin
        pruebas = 0;
        errores = 0;

        // ---- la tabla de la seccion 12 (RS1D RS2D RDE RESULTSRCE PCSRCE) -------
        fila("nada que detectar",            5'd5, 5'd6, 5'd7, 2'b00, 1'b0,  1'b0, 1'b0, 1'b0, 1'b0);
        fila("depende de un add: forwarding", 5'd5, 5'd6, 5'd5, 2'b00, 1'b0,  1'b0, 1'b0, 1'b0, 1'b0);
        fila("load-use por rs1",             5'd5, 5'd6, 5'd5, 2'b01, 1'b0,  1'b1, 1'b1, 1'b0, 1'b1);
        fila("load-use por rs2",             5'd5, 5'd6, 5'd6, 2'b01, 1'b0,  1'b1, 1'b1, 1'b0, 1'b1);
        fila("un lw, pero a otro registro",  5'd5, 5'd6, 5'd7, 2'b01, 1'b0,  1'b0, 1'b0, 1'b0, 1'b0);
        fila("jal: su PC+4 ya existe",       5'd5, 5'd6, 5'd5, 2'b10, 1'b0,  1'b0, 1'b0, 1'b0, 1'b0);
        fila("lui: mirar solo el bit 0 pararia de mas", 5'd5, 5'd6, 5'd5, 2'b11, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0);
        fila("salto tomado",                 5'd5, 5'd6, 5'd7, 2'b00, 1'b1,  1'b0, 1'b0, 1'b1, 1'b1);

        // ---- lui con dependencia por rs2 y por rs1+rs2: tampoco para ------------
        fila("lui con dependencia por rs2",  5'd5, 5'd6, 5'd6, 2'b11, 1'b0,  1'b0, 1'b0, 1'b0, 1'b0);
        fila("lui con dependencia por las dos", 5'd6, 5'd6, 5'd6, 2'b11, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0);
        fila("jal con dependencia por rs2",  5'd5, 5'd6, 5'd6, 2'b10, 1'b0,  1'b0, 1'b0, 1'b0, 1'b0);
        fila("load-use por las dos a la vez", 5'd6, 5'd6, 5'd6, 2'b01, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1);

        // ---- barrido exhaustivo contra la condicion de la guia -----------------
        for (a = 0; a < 8; a = a + 1)
          for (b = 0; b < 8; b = b + 1)
            for (c = 0; c < 8; c = c + 1)
              for (s = 0; s < 4; s = s + 1)
                for (p = 0; p < 2; p = p + 1) begin
                    rs1_d = a[4:0]; rs2_d = b[4:0]; rd_e = c[4:0];
                    result_src_e = s[1:0]; pc_src_e = p[0]; #1;
                    lw     = (s == 1) && (a == c || b == c);
                    esp_sf = lw;
                    esp_sd = lw;
                    esp_fd = p[0];
                    esp_fe = lw | p[0];
                    comprobar("barrido [StallF]", stall_f, esp_sf);
                    comprobar("barrido [StallD]", stall_d, esp_sd);
                    comprobar("barrido [FlushD]", flush_d, esp_fd);
                    comprobar("barrido [FlushE]", flush_e, esp_fe);
                    // StallF, StallD y FlushE van juntas cuando hay load-use
                    comprobar("las tres van juntas (StallF==StallD)", stall_f, stall_d);
                    if (lw) comprobar("load-use: FlushE tambien se activa", flush_e, 1'b1);
                end

        // los registros de 5 bits completos cuentan: x16 no es x0
        fila("x16 contra x0: no coinciden (bit alto)", 5'd16, 5'd1, 5'd0, 2'b01, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0);
        fila("x31 contra x31: coinciden",    5'd31, 5'd1, 5'd31, 2'b01, 1'b0, 1'b1, 1'b1, 1'b0, 1'b1);

        $display("--------------------------------------------------");
        $display("pruebas: %0d    errores: %0d", pruebas, errores);
        if (errores == 0) $display("tb_hazard: PASS");
        else              $display("tb_hazard: FAIL");
        $display("--------------------------------------------------");
        $finish;
    end

endmodule
