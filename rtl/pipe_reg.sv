// =============================================================================
// pipe_reg.sv - Registro de segmentacion (IF/ID, ID/EX, EX/MEM, MEM/WB)
//
// Un flip-flop D de ancho parametrizable con los tres puertos que pide la guia:
//   - d / q : el dato que entra y el que sale (todos los campos del registro,
//             concatenados en un solo vector por quien lo instancia)
//   - en    : habilitacion. Con en = 0 el registro se queda con su valor: asi
//             se congela una etapa (StallD congela IF/ID).
//   - clr   : borrado SINCRONO. Pone todo a cero en el flanco: asi se mete una
//             burbuja (FlushE vacia ID/EX) o se mata una instruccion (FlushD).
//
// Un registro de segmentacion a cero ES un nop: todas sus senales de control
// valen 0, asi que no escribe registro, no escribe memoria y no salta.
//
// Si clr y en llegan a la vez, GANA clr: matar una instruccion nunca debe
// perderse porque otra senal pidiera congelar. (En este diseno no coinciden.)
// =============================================================================
module pipe_reg #(
    parameter int W = 32
)(
    input  logic         clk,
    input  logic         en,
    input  logic         clr,
    input  logic [W-1:0] d,
    output logic [W-1:0] q
);

    always_ff @(posedge clk) begin
        if (clr)     q <= '0;
        else if (en) q <= d;
    end

    // Solo simulacion: que el registro no arranque en X antes del primer reset.
    // synthesis translate_off
    initial q = '0;
    // synthesis translate_on

endmodule
