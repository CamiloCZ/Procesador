// =============================================================================
// tb_segmentado.sv - Banco de pruebas del procesador segmentado
//
// Un procesador segmentado mal construido pasa muchos programas: esta es la
// trampa del taller. Por eso aqui se prueba de DOS formas:
//
//   A. La regresion del Taller 2: los tres programas del instructor (humo,
//      completo, bytes) con EXACTAMENTE las mismas comprobaciones de tb_cpu.
//   B. Los casos dificiles a proposito (prog/seg_*.s): cada uno provoca un
//      defecto de la seccion 19 de la guia. Cada programa corre en el segmentado
//      y en el monociclo del Taller 2 (la referencia: "la ejecucion instruccion
//      a instruccion") y se comparan los 32 registros y 20 palabras de memoria;
//      ademas se comprueban a mano los valores que cada defecto cambiaria.
//
// Al final se cuentan los ciclos de seg_bench.s en los dos procesadores.
// =============================================================================
`timescale 1ns/1ps

module tb_segmentado;

    localparam int CICLOS = 500;

    logic clk;
    logic rst;
    logic en;

    int pruebas;
    int errores;

    // ---- A. los tres programas del Taller 2, en el segmentado ----------------
    riscv_segmentado #(.INIT_FILE("prog/humo.hex"))     seg_humo     (.clk(clk), .rst(rst), .en(en));
    riscv_segmentado #(.INIT_FILE("prog/completo.hex")) seg_completo (.clk(clk), .rst(rst), .en(en));
    riscv_segmentado #(.INIT_FILE("prog/bytes.hex"))    seg_bytes    (.clk(clk), .rst(rst), .en(en));

    // ---- B. los programas dirigidos: segmentado y referencia monociclo -------
    riscv_segmentado #(.INIT_FILE("prog/seg_dependencias.hex")) seg_dep   (.clk(clk), .rst(rst), .en(en));
    riscv_monociclo  #(.INIT_FILE("prog/seg_dependencias.hex")) ref_dep   (.clk(clk), .rst(rst), .en(en));
    riscv_segmentado #(.INIT_FILE("prog/seg_cargas.hex"))       seg_carg  (.clk(clk), .rst(rst), .en(en));
    riscv_monociclo  #(.INIT_FILE("prog/seg_cargas.hex"))       ref_carg  (.clk(clk), .rst(rst), .en(en));
    riscv_segmentado #(.INIT_FILE("prog/seg_saltos.hex"))       seg_salt  (.clk(clk), .rst(rst), .en(en));
    riscv_monociclo  #(.INIT_FILE("prog/seg_saltos.hex"))       ref_salt  (.clk(clk), .rst(rst), .en(en));
    riscv_segmentado #(.INIT_FILE("prog/seg_bench.hex"))        seg_bench (.clk(clk), .rst(rst), .en(en));
    riscv_monociclo  #(.INIT_FILE("prog/seg_bench.hex"))        ref_bench (.clk(clk), .rst(rst), .en(en));

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task automatic comprobar(input string       programa,
                             input string       nota,
                             input logic [31:0] obtenido,
                             input logic [31:0] esperado);
        pruebas = pruebas + 1;
        if (obtenido !== esperado) begin
            errores = errores + 1;
            $display("  FALLO [%-8s] %-44s obtenido=0x%08h  esperado=0x%08h",
                     programa, nota, obtenido, esperado);
        end
    endtask

    // Compara el segmentado con su referencia: 32 registros y 20 palabras de memoria.
    // (macro porque las instancias se nombran con referencia jerarquica)
    `define COMPARAR(NOMBRE, SEG, REF)                                              \
        for (k = 0; k < 32; k = k + 1) begin                                        \
            pruebas = pruebas + 1;                                                  \
            if (SEG.rf.regs[k] !== REF.rf.regs[k]) begin                            \
                errores = errores + 1;                                              \
                $display("  FALLO [%-8s] x%0d: segmentado=0x%08h  monociclo=0x%08h", \
                         NOMBRE, k, SEG.rf.regs[k], REF.rf.regs[k]);                \
            end                                                                     \
        end                                                                         \
        for (k = 0; k < 20; k = k + 1) begin                                        \
            pruebas = pruebas + 1;                                                  \
            if (SEG.dmem.mem[k] !== REF.dmem.mem[k]) begin                          \
                errores = errores + 1;                                              \
                $display("  FALLO [%-8s] Mem[%0d]: segmentado=0x%08h  monociclo=0x%08h", \
                         NOMBRE, k, SEG.dmem.mem[k], REF.dmem.mem[k]);              \
            end                                                                     \
        end

    // ---- conteo de ciclos de seg_bench.s ------------------------------------------
    // Se cuenta hasta que el centinela (x31) queda escrito: la ULTIMA instruccion
    // util ya termino. Mismo criterio en los dos procesadores.
    int ciclo_actual;
    int ciclos_seg;
    int ciclos_mono;
    initial begin ciclo_actual = 0; ciclos_seg = 0; ciclos_mono = 0; end

    always @(posedge clk) begin
        if (!rst) begin
            ciclo_actual = ciclo_actual + 1;
            if (ciclos_seg  == 0 && seg_bench.rf.regs[31] !== 32'd0) ciclos_seg  = ciclo_actual;
            if (ciclos_mono == 0 && ref_bench.rf.regs[31] !== 32'd0) ciclos_mono = ciclo_actual;
        end
    end

    int k;

    initial begin
        $dumpfile("build/tb_segmentado.vcd");
        $dumpvars(0, tb_segmentado);

        pruebas = 0;
        errores = 0;

        en  = 1'b1;
        rst = 1'b1;
        repeat (2) @(posedge clk);
        rst = 1'b0;

        repeat (CICLOS) @(posedge clk);
        #1;

        // =====================================================================
        // A. Regresion del Taller 2: las mismas comprobaciones que tb_cpu
        // =====================================================================
        comprobar("humo", "addi x1, x0, 5",        seg_humo.rf.regs[1],  32'd5);
        comprobar("humo", "addi x2, x0, 10",       seg_humo.rf.regs[2],  32'd10);
        comprobar("humo", "add  x3, x1, x2",       seg_humo.rf.regs[3],  32'd15);
        comprobar("humo", "sw   x3, 0(x0)",        seg_humo.dmem.mem[0], 32'd15);

        comprobar("completo", "ra tras jal (x1 == ra)",      seg_completo.rf.regs[1],  32'h0000004C);
        comprobar("completo", "addi x2, x0, 10",             seg_completo.rf.regs[2],  32'd10);
        comprobar("completo", "add  x3, x1, x2",             seg_completo.rf.regs[3],  32'd15);
        comprobar("completo", "sub  x4, x2, x1",             seg_completo.rf.regs[4],  32'd5);
        comprobar("completo", "and  x5, x1, x2",             seg_completo.rf.regs[5],  32'd0);
        comprobar("completo", "or   x6, x1, x2",             seg_completo.rf.regs[6],  32'd15);
        comprobar("completo", "xor  x7, x1, x2",             seg_completo.rf.regs[7],  32'd15);
        comprobar("completo", "slt  x8, x1, x2",             seg_completo.rf.regs[8],  32'd1);
        comprobar("completo", "lw   x9, 0(x0)",              seg_completo.rf.regs[9],  32'd15);
        comprobar("completo", "sw   x3, 0(x0)",              seg_completo.dmem.mem[0], 32'd15);
        comprobar("completo", "branch no tomado: x10 = 1",   seg_completo.rf.regs[10], 32'd1);
        comprobar("completo", "branch tomado: x11 = 2",      seg_completo.rf.regs[11], 32'd2);
        comprobar("completo", "addi x12, x0, 3",             seg_completo.rf.regs[12], 32'd3);
        comprobar("completo", "lui  x13, 0x12345",           seg_completo.rf.regs[13], 32'h12345000);
        comprobar("completo", "jal duplica + jalr ret",      seg_completo.rf.regs[14], 32'd40);
        comprobar("completo", "sltu (detecta el bug de op[5])", seg_completo.rf.regs[15], 32'd1);
        comprobar("completo", "x0 cableado a cero",          seg_completo.rf.regs[0],  32'd0);

        comprobar("bytes", "lui + addi = 0xDEADBEEF",  seg_bytes.rf.regs[2],  32'hDEADBEEF);
        comprobar("bytes", "lb  con signo",            seg_bytes.rf.regs[3],  32'hFFFFFFEF);
        comprobar("bytes", "lbu sin signo",            seg_bytes.rf.regs[4],  32'h000000EF);
        comprobar("bytes", "lh  con signo",            seg_bytes.rf.regs[5],  32'hFFFFBEEF);
        comprobar("bytes", "lhu sin signo",            seg_bytes.rf.regs[6],  32'h0000BEEF);
        comprobar("bytes", "sb sin pisar los vecinos", seg_bytes.rf.regs[8],  32'hDEAD55EF);
        comprobar("bytes", "sh sin pisar los vecinos", seg_bytes.rf.regs[10], 32'h012355EF);
        comprobar("bytes", "lhu de la media alta",     seg_bytes.rf.regs[11], 32'h00000123);
        comprobar("bytes", "la fila tras sb y sh",     seg_bytes.dmem.mem[0], 32'h012355EF);

        // =====================================================================
        // B1. seg_dependencias.s - forwarding
        // =====================================================================
        `COMPARAR("dep", seg_dep, ref_dep)

        comprobar("dep", "(1) dist 1 por A: x5 = 110",            seg_dep.rf.regs[5],  32'd110);
        comprobar("dep", "(1) dist 1 por B: x6 = 210",            seg_dep.rf.regs[6],  32'd210);
        comprobar("dep", "(2) dist 2 por A: x8 = 110",            seg_dep.rf.regs[8],  32'd110);
        comprobar("dep", "(2) dist 2 por B: x11 = 207",           seg_dep.rf.regs[11], 32'd207);
        comprobar("dep", "(3) dist 3 (banco): x13 = 20",          seg_dep.rf.regs[13], 32'd20);
        comprobar("dep", "(4) prioridad EX/MEM: x15 = 110",       seg_dep.rf.regs[15], 32'd110);
        comprobar("dep", "(5) x0 por A: x16 = 3",                 seg_dep.rf.regs[16], 32'd3);
        comprobar("dep", "(5) x0 por B: x18 = 3",                 seg_dep.rf.regs[18], 32'd3);
        comprobar("dep", "(5) x0 vale cero",                      seg_dep.rf.regs[0],  32'd0);
        comprobar("dep", "(6) sw no adelanta su direccion: x19 = 55", seg_dep.rf.regs[19], 32'd55);
        comprobar("dep", "(6) beq no adelanta su resta: x25 = 110",   seg_dep.rf.regs[25], 32'd110);
        comprobar("dep", "(7) lui dist 1: x27 = 0x12345000",      seg_dep.rf.regs[27], 32'h12345000);
        comprobar("dep", "(7) lui dist 2: x29 = 0xABCDE000",      seg_dep.rf.regs[29], 32'hABCDE000);
        comprobar("dep", "(8) dato del store adelantado: Mem[3]", seg_dep.dmem.mem[3], 32'd10);
        comprobar("dep", "(8) load -> store: Mem[4] = 10",        seg_dep.dmem.mem[4], 32'd10);
        comprobar("dep", "el store de (6) escribio Mem[6] = 3",   seg_dep.dmem.mem[6], 32'd3);
        comprobar("dep", "centinela x31 = 1",                     seg_dep.rf.regs[31], 32'd1);

        // =====================================================================
        // B2. seg_cargas.s - load-use
        // =====================================================================
        `COMPARAR("cargas", seg_carg, ref_carg)

        comprobar("cargas", "(1) load-use por rs1: x6 = 26",       seg_carg.rf.regs[6],  32'd26);
        comprobar("cargas", "(2) load-use por rs2: x8 = 26",       seg_carg.rf.regs[8],  32'd26);
        comprobar("cargas", "(3) por las dos: x11 = 42",           seg_carg.rf.regs[11], 32'd42);
        comprobar("cargas", "(4) con una independiente: x14 = 6",  seg_carg.rf.regs[14], 32'd6);
        comprobar("cargas", "(5) acumulador una sola vez: x20 = 121", seg_carg.rf.regs[20], 32'd121);
        comprobar("cargas", "(5b) addi x26,x26,1 una sola vez: x26 = 22", seg_carg.rf.regs[26], 32'd22);
        comprobar("cargas", "(6) load -> beq: ranura 1 muerta",    seg_carg.rf.regs[30], 32'd0);
        comprobar("cargas", "(6) load -> beq: ranura 2 muerta",    seg_carg.rf.regs[29], 32'd0);
        comprobar("cargas", "(7) load -> load por direccion: x21 = 8", seg_carg.rf.regs[21], 32'd8);
        comprobar("cargas", "(8) lb + uso: x23 = 42",              seg_carg.rf.regs[23], 32'd42);
        comprobar("cargas", "(9) lui + uso: x25 = 0x01578000",     seg_carg.rf.regs[25], 32'h01578000);
        comprobar("cargas", "centinela x31 = 1",                   seg_carg.rf.regs[31], 32'd1);

        // =====================================================================
        // B3. seg_saltos.s - salto tomado
        // =====================================================================
        `COMPARAR("saltos", seg_salt, ref_salt)

        comprobar("saltos", "(1) beq tomado: x4 = 7",              seg_salt.rf.regs[4],  32'd7);
        comprobar("saltos", "(1) ranura 1 (addi) sin rastro: x28", seg_salt.rf.regs[28], 32'd0);
        comprobar("saltos", "(1) ranura 2 (sw) sin rastro: Mem[10]", seg_salt.dmem.mem[10], 32'd0);
        comprobar("saltos", "(2) blt tomado: x7 = 0",              seg_salt.rf.regs[7],  32'd0);
        comprobar("saltos", "(2) bltu no tomado: x8 = 1",          seg_salt.rf.regs[8],  32'd1);
        comprobar("saltos", "(2) bge tomado: x9 = 0",              seg_salt.rf.regs[9],  32'd0);
        comprobar("saltos", "(2) bgeu no tomado: x11 = 1",         seg_salt.rf.regs[11], 32'd1);
        comprobar("saltos", "(2) bne tomado: x12 = 0",             seg_salt.rf.regs[12], 32'd0);
        comprobar("saltos", "(2) beq no tomado: x13 = 1",          seg_salt.rf.regs[13], 32'd1);
        comprobar("saltos", "(3) jal + jalr: vuelve a x22 = 1",    seg_salt.rf.regs[22], 32'd1);
        comprobar("saltos", "(3) cuerpo de la funcion: x23 = 7",   seg_salt.rf.regs[23], 32'd7);
        comprobar("saltos", "(3) PC tras el jalr sin bit 0 sucio",  {31'b0, seg_salt.rf.regs[26][0]}, 32'd0);
        comprobar("saltos", "(4) bucle 4 vueltas: x24 = 10",       seg_salt.rf.regs[24], 32'd10);
        comprobar("saltos", "(4) contador llega a 0: x25 = 0",     seg_salt.rf.regs[25], 32'd0);
        comprobar("saltos", "centinela x31 = 1",                   seg_salt.rf.regs[31], 32'd1);

        // =====================================================================
        // B4. seg_bench.s - el resultado, y los ciclos
        // =====================================================================
        `COMPARAR("bench", seg_bench, ref_bench)

        comprobar("bench", "suma 1..16: x4 = 136",   seg_bench.rf.regs[4],  32'd136);
        comprobar("bench", "Mem[16] = 136",          seg_bench.dmem.mem[16], 32'd136);
        comprobar("bench", "centinela x31 = 1",      seg_bench.rf.regs[31], 32'd1);

        $display("");
        $display("seg_bench.s: ciclos hasta terminar");
        $display("  monociclo (Taller 2) : %0d ciclos", ciclos_mono);
        $display("  segmentado           : %0d ciclos", ciclos_seg);

        $display("--------------------------------------------------");
        $display("pruebas: %0d    errores: %0d", pruebas, errores);
        if (errores == 0) $display("tb_segmentado: PASS");
        else              $display("tb_segmentado: FAIL");
        $display("--------------------------------------------------");

        $finish;
    end

endmodule
