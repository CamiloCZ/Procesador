// =============================================================================
// tb_pipe_reg.sv - Banco de pruebas del registro de segmentacion
//
// Los tres puertos hacen falta: sin habilitacion no se puede parar, sin borrado
// no se puede meter una burbuja. Se prueba cada uno por separado y la
// prioridad cuando coinciden.
// =============================================================================
`timescale 1ns/1ps

module tb_pipe_reg;

    logic        clk;
    logic        en, clr;
    logic [31:0] d, q;
    logic [4:0]  d5, q5;

    int pruebas;
    int errores;

    pipe_reg #(.W (32)) dut   (.clk(clk), .en(en), .clr(clr), .d(d),  .q(q));
    pipe_reg #(.W (5))  dut5  (.clk(clk), .en(en), .clr(clr), .d(d5), .q(q5));

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task automatic comprobar(input string nota, input logic [31:0] obtenido, input logic [31:0] esperado);
        pruebas = pruebas + 1;
        if (obtenido !== esperado) begin
            errores = errores + 1;
            $display("  FALLO %-44s obtenido=0x%08h  esperado=0x%08h", nota, obtenido, esperado);
        end
    endtask

    // aplica entradas, espera al flanco de subida y mira la salida un poco despues
    task automatic ciclo(input logic en_i, input logic clr_i, input logic [31:0] d_i);
        en = en_i; clr = clr_i; d = d_i; d5 = d_i[4:0];
        @(posedge clk); #1;
    endtask

    initial begin
        pruebas = 0;
        errores = 0;

        ciclo(1'b1, 1'b0, 32'hDEADBEEF);
        comprobar("carga con en = 1",                    q,  32'hDEADBEEF);

        ciclo(1'b0, 1'b0, 32'h12345678);
        comprobar("en = 0: se queda con el valor",       q,  32'hDEADBEEF);

        ciclo(1'b0, 1'b0, 32'hCAFEF00D);
        comprobar("en = 0 de nuevo: sigue igual",        q,  32'hDEADBEEF);

        ciclo(1'b1, 1'b0, 32'h0BADF00D);
        comprobar("en = 1 otra vez: carga",              q,  32'h0BADF00D);

        ciclo(1'b1, 1'b1, 32'hFFFFFFFF);
        comprobar("clr = 1: se pone a cero (burbuja)",   q,  32'h00000000);

        ciclo(1'b1, 1'b0, 32'h00000042);
        comprobar("tras el borrado vuelve a cargar",     q,  32'h00000042);

        ciclo(1'b0, 1'b1, 32'hFFFFFFFF);
        comprobar("clr con en = 0: GANA clr",            q,  32'h00000000);

        // el borrado es sincrono: sin flanco, no pasa nada
        en = 1'b1; clr = 1'b0; d = 32'h000000AA;
        @(posedge clk); #1;
        clr = 1'b1; #2;
        comprobar("clr es sincrono: antes del flanco no actua", q, 32'h000000AA);
        @(posedge clk); #1;
        comprobar("clr actua en el flanco",              q,  32'h00000000);

        // ancho parametrizable (5 bits)
        ciclo(1'b1, 1'b0, 32'h0000001F);
        comprobar("ancho 5: carga",                      {27'b0, q5}, 32'h0000001F);
        ciclo(1'b0, 1'b0, 32'h00000003);
        comprobar("ancho 5: en = 0 retiene",             {27'b0, q5}, 32'h0000001F);
        ciclo(1'b1, 1'b1, 32'h00000003);
        comprobar("ancho 5: clr",                        {27'b0, q5}, 32'h00000000);

        $display("--------------------------------------------------");
        $display("pruebas: %0d    errores: %0d", pruebas, errores);
        if (errores == 0) $display("tb_pipe_reg: PASS");
        else              $display("tb_pipe_reg: FAIL");
        $display("--------------------------------------------------");
        $finish;
    end

endmodule
