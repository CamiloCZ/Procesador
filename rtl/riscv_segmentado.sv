// =============================================================================
// riscv_segmentado.sv - Procesador RV32I de cinco etapas (IF, ID, EX, MEM, WB)
//
// Parte del riscv_monociclo del Taller 2, SIN cambiar ninguna de sus cajas: la
// ALU, el banco, el generador de inmediatos, la unidad de control, las dos
// memorias, los mux y los sumadores son los mismos modulos. Lo nuevo:
//   - 4 registros de segmentacion (pipe_reg): IF/ID, ID/EX, EX/MEM, MEM/WB
//   - forwarding_unit (EX) y hazard_unit (ID)
//   - dos multiplexores de tres entradas delante de la ALU (un mux4 con la
//     cuarta entrada sin uso) y el cableado entre todo eso.
//
// Mismos puertos y mismos nombres de instancia que el monociclo: el testbench
// sigue leyendo dut.rf.regs[i] y dut.dmem.mem[i].
//
// SUFIJOS DE ETAPA: _f (IF), _d (ID), _e (EX), _m (MEM), _w (WB).
//   rd_m = "el rd de la instruccion que en este ciclo esta en MEM".
// =============================================================================
module riscv_segmentado #(
    parameter int IMEM_DEPTH = 256,
    parameter int DMEM_DEPTH = 256,
    parameter     INIT_FILE  = ""
)(
    input logic clk,
    input logic rst,
    input logic en
);

    import riscv_pkg::*;

    // =========================================================================
    // CABLES, ordenados por etapa
    // =========================================================================

    // ---- IF -----------------------------------------------------------------
    logic [31:0] pc_f, pc_plus4_f, pc_next, instr_f;

    // ---- ID -----------------------------------------------------------------
    logic [31:0] instr_d, pc_d, pc_plus4_d;
    logic [31:0] rd1_d, rd2_d, imm_ext_d;
    logic [6:0]  opcode_d;
    logic [2:0]  funct3_d;
    logic        funct7b5_d;
    logic [4:0]  rs1_d, rs2_d, rd_d;
    // senales de control generadas en ID (dependen solo de la instruccion)
    logic        reg_write_d, alu_src_a_d, alu_src_b_d, mem_write_d;
    logic        branch_d, jump_d, jalr_d;
    logic [2:0]  imm_src_d;
    logic [1:0]  result_src_d;
    logic [3:0]  alu_control_d;

    // ---- EX -----------------------------------------------------------------
    logic [31:0] rd1_e, rd2_e, pc_e, pc_plus4_e, imm_ext_e;
    logic [4:0]  rs1_e, rs2_e, rd_e;
    logic [2:0]  funct3_e;
    logic        reg_write_e, mem_write_e, jump_e, branch_e, jalr_e;
    logic        alu_src_a_e, alu_src_b_e;
    logic [1:0]  result_src_e;
    logic [3:0]  alu_control_e;
    logic [1:0]  forward_a_e, forward_b_e;
    logic [31:0] fwd_a_e, fwd_b_e;            // operandos ya adelantados
    logic [31:0] src_a_e, src_b_e, alu_result_e, result_e;
    logic [31:0] pc_plus_imm_e, pc_target_e;
    logic        zero_e, less_e, less_u_e;
    logic        branch_taken_e, pc_src_e;

    // ---- MEM ----------------------------------------------------------------
    logic [31:0] result_m, write_data_m, pc_plus4_m, pc_target_m, read_data_m;
    logic [4:0]  rd_m;
    logic [2:0]  funct3_m;
    logic        mem_write_m, reg_write_m;
    logic [1:0]  result_src_m;

    // ---- WB -----------------------------------------------------------------
    logic [31:0] read_data_w, result_reg_w, pc_plus4_w, result_w;
    logic [4:0]  rd_w;
    logic        reg_write_w;
    logic [1:0]  result_src_w;

    // ---- las dos unidades nuevas ---------------------------------------------
    logic stall_f, stall_d, flush_d, flush_e;

    // =========================================================================
    // ETAPA IF: busca la instruccion y calcula PC+4
    // =========================================================================
    pc registro_pc (
        .clk     (clk),
        .rst     (rst),
        .en      (en & ~stall_f),             // StallF congela el PC
        .pc_next (pc_next),
        .pc      (pc_f)
    );

    adder add_pc4 (
        .a (pc_f),
        .b (32'd4),
        .y (pc_plus4_f)
    );

    instruction_memory #(
        .DEPTH     (IMEM_DEPTH),
        .INIT_FILE (INIT_FILE)
    ) imem (
        .addr  (pc_f),
        .instr (instr_f)
    );

    // el proximo PC: secuencial, o el destino del salto que se resolvio en EX
    mux2 #(.W (32)) mux_pc (
        .d0  (pc_plus4_f),
        .d1  (pc_target_e),
        .sel (pc_src_e),
        .y   (pc_next)
    );

    // =========================================================================
    // REGISTRO IF/ID: la instruccion, el PC y PC+4
    // =========================================================================
    pipe_reg #(.W (96)) reg_if_id (
        .clk (clk),
        .en  (~stall_d),                      // StallD congela IF/ID
        .clr (flush_d | rst),                 // FlushD mata la instruccion de IF
        .d   ({instr_f, pc_f, pc_plus4_f}),
        .q   ({instr_d, pc_d, pc_plus4_d})
    );

    // =========================================================================
    // ETAPA ID: decodifica y lee el banco
    // =========================================================================
    assign opcode_d   = instr_d[6:0];
    assign rd_d       = instr_d[11:7];
    assign funct3_d   = instr_d[14:12];
    assign rs1_d      = instr_d[19:15];
    assign rs2_d      = instr_d[24:20];
    assign funct7b5_d = instr_d[30];

    // La unidad de control del Taller 2, sin cambios. Su entrada de banderas y su
    // salida pc_src no sirven en ID (el salto se resuelve en EX): las banderas se
    // atan a 0 y pc_src se deja sin usar. branch y jump viajan a EX.
    control_unit control (
        .opcode      (opcode_d),
        .funct3      (funct3_d),
        .funct7b5    (funct7b5_d),
        .zero        (1'b0),
        .less        (1'b0),
        .less_u      (1'b0),
        .reg_write   (reg_write_d),
        .imm_src     (imm_src_d),
        .alu_src_a   (alu_src_a_d),
        .alu_src_b   (alu_src_b_d),
        .mem_write   (mem_write_d),
        .result_src  (result_src_d),
        .branch      (branch_d),
        .jump        (jump_d),
        .jalr        (jalr_d),
        .alu_control (alu_control_d),
        .pc_src      ()
    );

    // El banco del Taller 2 ESCRIBE EN EL FLANCO DE SUBIDA. La guia (seccion 5)
    // da por hecho que escribe en el primer medio ciclo y lee en el segundo, de
    // modo que una escritura (WB) y una lectura (ID) en el mismo ciclo entregan
    // el valor nuevo: eso es lo que resuelve la distancia 3 sin hardware extra.
    // Se consigue sin tocar el modulo dandole el reloj invertido: escribe en el
    // flanco de BAJADA, a mitad del ciclo de WB.
    logic clk_n;
    assign clk_n = ~clk;

    register_file rf (
        .clk (clk_n),
        .we  (reg_write_w),
        .rs1 (rs1_d),
        .rs2 (rs2_d),
        .rd  (rd_w),
        .wd3 (result_w),                      // "lo que se escribe en rd: vuelve a ID"
        .rd1 (rd1_d),
        .rd2 (rd2_d)
    );

    imm_gen ig (
        .instr   (instr_d),
        .imm_src (imm_src_d),
        .imm_ext (imm_ext_d)
    );

    hazard_unit hazard (
        .rs1_d        (rs1_d),
        .rs2_d        (rs2_d),
        .rd_e         (rd_e),
        .result_src_e (result_src_e),
        .pc_src_e     (pc_src_e),
        .stall_f      (stall_f),
        .stall_d      (stall_d),
        .flush_d      (flush_d),
        .flush_e      (flush_e)
    );

    // =========================================================================
    // REGISTRO ID/EX
    //   datos  : RD1, RD2, PC, PC+4, ImmExt, rs1, rs2 (para el forwarding), rd,
    //            funct3 (lo usan el salto en EX y la memoria en MEM)
    //   control: EX {ALUSrcA, ALUSrcB, ALUControl, Branch, Jump, jalr}
    //            MEM {MemWrite}   WB {RegWrite, ResultSrc}
    //   ResultSrc tambien lo necesitan EX (mux de resultado) y la unidad de riesgos.
    // =========================================================================
    pipe_reg #(.W (191)) reg_id_ex (
        .clk (clk),
        .en  (1'b1),
        .clr (flush_e | rst),                 // FlushE mete una burbuja en EX
        .d   ({rd1_d, rd2_d, pc_d, pc_plus4_d, imm_ext_d,
               rs1_d, rs2_d, rd_d, funct3_d,
               reg_write_d, result_src_d, mem_write_d, jump_d, branch_d, jalr_d,
               alu_control_d, alu_src_a_d, alu_src_b_d}),
        .q   ({rd1_e, rd2_e, pc_e, pc_plus4_e, imm_ext_e,
               rs1_e, rs2_e, rd_e, funct3_e,
               reg_write_e, result_src_e, mem_write_e, jump_e, branch_e, jalr_e,
               alu_control_e, alu_src_a_e, alu_src_b_e})
    );

    // =========================================================================
    // ETAPA EX: forwarding, ALU, destino de salto y valor definitivo de rd
    // =========================================================================
    forwarding_unit forwarding (
        .rs1_e       (rs1_e),
        .rs2_e       (rs2_e),
        .rd_m        (rd_m),
        .rd_w        (rd_w),
        .reg_write_m (reg_write_m),
        .reg_write_w (reg_write_w),
        .forward_a_e (forward_a_e),
        .forward_b_e (forward_b_e)
    );

    // Los dos multiplexores de tres entradas (un mux4 con la entrada 11 sin uso):
    //   00 = banco   01 = ResultW (MEM/WB, distancia 2)   10 = ALUResultM (EX/MEM, distancia 1)
    mux4 #(.W (32)) mux_fwd_a (
        .d00 (rd1_e),
        .d01 (result_w),
        .d10 (result_m),
        .d11 (32'd0),
        .sel (forward_a_e),
        .y   (fwd_a_e)
    );

    mux4 #(.W (32)) mux_fwd_b (
        .d00 (rd2_e),
        .d01 (result_w),
        .d10 (result_m),
        .d11 (32'd0),
        .sel (forward_b_e),
        .y   (fwd_b_e)
    );

    // Despues del adelantamiento, los mux de operando del Taller 2: rs1 o PC
    // (auipc) y rs2 o inmediato.
    mux2 #(.W (32)) mux_a (
        .d0  (fwd_a_e),
        .d1  (pc_e),
        .sel (alu_src_a_e),
        .y   (src_a_e)
    );

    mux2 #(.W (32)) mux_b (
        .d0  (fwd_b_e),
        .d1  (imm_ext_e),
        .sel (alu_src_b_e),
        .y   (src_b_e)
    );

    alu alu_i (
        .src_a       (src_a_e),
        .src_b       (src_b_e),
        .alu_control (alu_control_e),
        .alu_result  (alu_result_e),
        .zero        (zero_e),
        .less        (less_e),
        .less_u      (less_u_e)
    );

    // El multiplexor de ResultSrc, movido a EX para los tres casos que ya tienen
    // su valor aqui (ALU, PC+4, inmediato): EX/MEM lleva SIEMPRE el valor
    // definitivo de rd, y por eso se puede adelantar desde ahi (un lui seguido de
    // un uso de su rd adelanta el inmediato, no basura). Un load (01) no cabe en
    // EX: su dato aun no existe; aqui sale la direccion, que es lo que MEM usa.
    mux4 #(.W (32)) mux_res_e (
        .d00 (alu_result_e),
        .d01 (alu_result_e),
        .d10 (pc_plus4_e),
        .d11 (imm_ext_e),
        .sel (result_src_e),
        .y   (result_e)
    );

    adder add_tgt (
        .a (pc_e),
        .b (imm_ext_e),
        .y (pc_plus_imm_e)
    );

    mux2 #(.W (32)) mux_jalr (
        .d0  (pc_plus_imm_e),
        .d1  ({alu_result_e[31:1], 1'b0}),
        .sel (jalr_e),
        .y   (pc_target_e)
    );

    // El salto se resuelve en EX. En el Taller 2 esta decision vivia dentro de la
    // unidad de control, que veia las banderas de la ALU en el mismo ciclo; en
    // un pipeline las banderas existen una etapa despues de la decodificacion, asi
    // que la condicion se repite aqui con funct3E. Es la misma tabla.
    always_comb begin
        case (funct3_e)
            F3_BEQ : branch_taken_e = zero_e;
            F3_BNE : branch_taken_e = ~zero_e;
            F3_BLT : branch_taken_e = less_e;
            F3_BGE : branch_taken_e = ~less_e;
            F3_BLTU: branch_taken_e = less_u_e;
            F3_BGEU: branch_taken_e = ~less_u_e;
            default: branch_taken_e = 1'b0;
        endcase
    end

    assign pc_src_e = (branch_e & branch_taken_e) | jump_e;

    // =========================================================================
    // REGISTRO EX/MEM
    //   el resultado definitivo, el dato a escribir en memoria (rs2 YA adelantado),
    //   PC+4, el destino del salto, rd, funct3 y las senales de MEM y WB.
    //   PC+4 y el destino del salto se llevan por la tabla de la seccion 2; con el
    //   mux de resultado en EX y el salto resuelto en EX, ya no se consumen mas
    //   adelante.
    // =========================================================================
    pipe_reg #(.W (140)) reg_ex_mem (
        .clk (clk),
        .en  (1'b1),
        .clr (rst),
        .d   ({result_e, fwd_b_e, pc_plus4_e, pc_target_e, rd_e, funct3_e,
               mem_write_e, reg_write_e, result_src_e}),
        .q   ({result_m, write_data_m, pc_plus4_m, pc_target_m, rd_m, funct3_m,
               mem_write_m, reg_write_m, result_src_m})
    );

    // =========================================================================
    // ETAPA MEM
    // =========================================================================
    data_memory #(.DEPTH (DMEM_DEPTH)) dmem (
        .clk    (clk),
        .we     (mem_write_m),
        .funct3 (funct3_m),
        .addr   (result_m),
        .wd     (write_data_m),
        .rd     (read_data_m)
    );

    // =========================================================================
    // REGISTRO MEM/WB: dato leido, resultado, PC+4, rd y senales de WB
    // =========================================================================
    pipe_reg #(.W (104)) reg_mem_wb (
        .clk (clk),
        .en  (1'b1),
        .clr (rst),
        .d   ({read_data_m, result_m, pc_plus4_m, rd_m, reg_write_m, result_src_m}),
        .q   ({read_data_w, result_reg_w, pc_plus4_w, rd_w, reg_write_w, result_src_w})
    );

    // =========================================================================
    // ETAPA WB: un load escribe el dato leido; los demas, el valor definitivo que
    // ya traian de EX. Se comparan los DOS bits de ResultSrcW (lui es 2'b11).
    // =========================================================================
    mux2 #(.W (32)) mux_res_w (
        .d0  (result_reg_w),
        .d1  (read_data_w),
        .sel (result_src_w == riscv_pkg::RES_MEM),
        .y   (result_w)
    );

endmodule
