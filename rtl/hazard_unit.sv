// =============================================================================
// hazard_unit.sv - Unidad de deteccion de riesgos (vive en ID)
//
// Combinacional pura. Hace DOS trabajos:
//
//   1. load-use: la de EX es un load y la de ID lee el registro que ese load va a
//      escribir (por rs1 o por rs2). El forwarding no puede resolverlo (el dato
//      sale de la memoria al final de MEM), asi que se retrasa UN ciclo a la
//      dependiente: StallF, StallD y FlushE se activan JUNTAS.
//          - StallF  congela el PC          (se vuelve a buscar la misma)
//          - StallD  congela IF/ID          (la dependiente se queda en ID)
//          - FlushE  vacia ID/EX            (entra una burbuja en EX)
//      Cada una sin las otras rompe el programa: parar sin vaciar ejecuta la
//      instruccion dos veces; vaciar sin parar pierde una instruccion.
//
//   2. salto tomado (PCSrcE = 1, se resuelve en EX): las dos instrucciones que
//      entraron detras son basura. FlushD vacia IF/ID y FlushE vacia ID/EX.
//      FlushD solo se activa por el salto; FlushE por las dos causas. Las dos
//      causas no pueden coincidir: una exige un load en EX y la otra un salto.
//
// OJO con la condicion de load: se comparan los DOS bits de ResultSrcE contra
// 2'b01. Comparar solo el bit 0 (como en Harris & Harris) es un error en este
// curso, porque ResultSrc = 2'b11 (lui) tambien tiene el bit 0 a uno y pararia
// de mas. Una parada de mas no cambia el resultado de ningun programa: solo la
// delata una prueba dirigida a esta unidad (tb_hazard).
// =============================================================================
module hazard_unit (
    input  logic [4:0] rs1_d,           // fuentes de la instruccion que esta en ID
    input  logic [4:0] rs2_d,
    input  logic [4:0] rd_e,            // destino de la que esta en EX
    input  logic [1:0] result_src_e,    // 2'b01 identifica un load
    input  logic       pc_src_e,        // 1 = el salto se toma (resuelto en EX)
    output logic       stall_f,
    output logic       stall_d,
    output logic       flush_d,
    output logic       flush_e
);

    logic lw_stall;

    assign lw_stall = (result_src_e == 2'b01) && ((rs1_d == rd_e) || (rs2_d == rd_e));

    assign stall_f = lw_stall;
    assign stall_d = lw_stall;
    assign flush_d = pc_src_e;
    assign flush_e = lw_stall | pc_src_e;

endmodule
