#!/usr/bin/env python3
"""
mutantes.py - Prueba de mutaciones: comprueba que las pruebas BUSCAN los defectos.

Un procesador segmentado mal construido pasa muchos programas. Para saber si las
pruebas del taller sirven, este script introduce a proposito, UNO A LA VEZ, cada
defecto de la tabla de la seccion 19 de la guia (y algunos mas), corre los cuatro
testbenches nuevos y anota quien lo detecta. Un defecto que NINGUNA prueba
detecta seria un agujero en las pruebas.

Trabaja sobre una copia temporal: no toca rtl/. Uso:   python3 tools/mutantes.py
"""
import os, re, shutil, subprocess, sys, tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IVERILOG = ["iverilog", "-g2012", "-Wno-timescale"]

BASE = ["riscv_pkg", "pc", "alu", "register_file", "instruction_memory", "adder", "mux2",
        "mux4", "imm_gen", "data_memory", "control_unit", "riscv_monociclo", "pipe_reg",
        "forwarding_unit", "hazard_unit", "riscv_segmentado"]

PRUEBAS = {  # testbench -> modulos que necesita
    "tb_pipe_reg":    ["pipe_reg"],
    "tb_forwarding":  ["forwarding_unit"],
    "tb_hazard":      ["hazard_unit"],
    "tb_segmentado":  BASE,
}

FA = "        if      ((rs1_e != 5'd0) && reg_write_m && (rs1_e == rd_m)) forward_a_e = 2'b10;\n        else if ((rs1_e != 5'd0) && reg_write_w && (rs1_e == rd_w)) forward_a_e = 2'b01;"
FB = "        if      ((rs2_e != 5'd0) && reg_write_m && (rs2_e == rd_m)) forward_b_e = 2'b10;\n        else if ((rs2_e != 5'd0) && reg_write_w && (rs2_e == rd_w)) forward_b_e = 2'b01;"

MUTANTES = [
 # (nombre, archivo, [(viejo, nuevo), ...], defecto de la guia)
 ("solo ForwardAE implementado", "forwarding_unit", [(FB, "        ;")],
  "seccion 5: implementar solo el mux de rs1"),
 ("prioridad invertida (MEM/WB antes que EX/MEM)", "forwarding_unit", [
   (FA, "        if      ((rs1_e != 5'd0) && reg_write_w && (rs1_e == rd_w)) forward_a_e = 2'b01;\n        else if ((rs1_e != 5'd0) && reg_write_m && (rs1_e == rd_m)) forward_a_e = 2'b10;"),
   (FB, "        if      ((rs2_e != 5'd0) && reg_write_w && (rs2_e == rd_w)) forward_b_e = 2'b01;\n        else if ((rs2_e != 5'd0) && reg_write_m && (rs2_e == rd_m)) forward_b_e = 2'b10;")],
  "seccion 7, tercero: doble hazard"),
 ("sin la condicion rs != 0 (x0 se adelanta)", "forwarding_unit", [
   ("(rs1_e != 5'd0) && ", ""), ("(rs2_e != 5'd0) && ", "")],
  "seccion 7, primero: x0"),
 ("sin la condicion RegWrite (se adelanta un sw o un beq)", "forwarding_unit", [
   ("reg_write_m && ", ""), ("reg_write_w && ", "")],
  "seccion 7, segundo: RegWrite"),
 ("sin el camino desde MEM/WB (solo distancia 1)", "forwarding_unit", [
   ("        else if ((rs1_e != 5'd0) && reg_write_w && (rs1_e == rd_w)) forward_a_e = 2'b01;", ""),
   ("        else if ((rs2_e != 5'd0) && reg_write_w && (rs2_e == rd_w)) forward_b_e = 2'b01;", "")],
  "seccion 5: la distancia 2"),
 ("EX/MEM solo lleva el resultado de la ALU (lui adelanta basura)", "riscv_segmentado", [
   (".d   ({result_e, fwd_b_e,", ".d   ({alu_result_e, fwd_b_e,")],
  "seccion 8: que valor se adelanta"),
 ("el store usa RD2 sin adelantar", "riscv_segmentado", [
   (".d   ({result_e, fwd_b_e,", ".d   ({result_e, rd2_e,")],
  "dato del store sin forwarding"),
 ("riesgos compara solo el bit 0 de ResultSrcE", "hazard_unit", [
   ("(result_src_e == 2'b01)", "(result_src_e[0])")],
  "seccion 12: Harris & Harris"),
 ("parada sin burbuja (falta FlushE en el load-use)", "hazard_unit", [
   ("assign flush_e = lw_stall | pc_src_e;", "assign flush_e = pc_src_e;")],
  "seccion 13: parar sin vaciar ID/EX"),
 ("burbuja sin parada (falta StallD)", "hazard_unit", [
   ("assign stall_d = lw_stall;", "assign stall_d = 1'b0;")],
  "seccion 13: vaciar sin parar IF/ID"),
 ("burbuja sin parada (falta StallF)", "hazard_unit", [
   ("assign stall_f = lw_stall;", "assign stall_f = 1'b0;")],
  "seccion 13: el PC sigue avanzando"),
 ("salto tomado sin FlushD", "hazard_unit", [
   ("assign flush_d = pc_src_e;", "assign flush_d = 1'b0;")],
  "seccion 14: la ranura de IF queda viva"),
 ("salto tomado sin FlushE", "hazard_unit", [
   ("assign flush_e = lw_stall | pc_src_e;", "assign flush_e = lw_stall;")],
  "seccion 14: la ranura de ID queda viva"),
 ("riesgos mira solo rs1D", "hazard_unit", [
   ("((rs1_d == rd_e) || (rs2_d == rd_e))", "(rs1_d == rd_e)")],
  "load-use por rs2 sin detectar"),
 ("riesgos mira solo rs2D", "hazard_unit", [
   ("((rs1_d == rd_e) || (rs2_d == rd_e))", "(rs2_d == rd_e)")],
  "load-use por rs1 sin detectar"),
 ("WB decide con el bit 0 de ResultSrcW (lui escribe el dato de memoria)", "riscv_segmentado", [
   (".sel (result_src_w == riscv_pkg::RES_MEM),", ".sel (result_src_w[0]),")],
  "el mismo error de la seccion 12, en WB"),
 ("el banco escribe en el flanco de subida (sin reloj invertido)", "riscv_segmentado", [
   (".clk (clk_n),", ".clk (clk),")],
  "seccion 5: la distancia 3"),
 ("forwarding desde MEM/WB toma la salida del registro, no ResultW", "riscv_segmentado", [
   (".d01 (result_w),\n        .d10 (result_m),\n        .d11 (32'd0),\n        .sel (forward_a_e),",
    ".d01 (result_reg_w),\n        .d10 (result_m),\n        .d11 (32'd0),\n        .sel (forward_a_e),"),
   (".d01 (result_w),\n        .d10 (result_m),\n        .d11 (32'd0),\n        .sel (forward_b_e),",
    ".d01 (result_reg_w),\n        .d10 (result_m),\n        .d11 (32'd0),\n        .sel (forward_b_e),")],
  "un load adelantado desde WB entrega la direccion"),
 ("jalr no pone a cero el bit 0 del destino", "riscv_segmentado", [
   (".d1  ({alu_result_e[31:1], 1'b0}),", ".d1  (alu_result_e),")],
  "destino impar"),
 ("el salto se toma sin mirar Branch (cualquier instruccion con funct3 de salto)", "riscv_segmentado", [
   ("assign pc_src_e = (branch_e & branch_taken_e) | jump_e;", "assign pc_src_e = branch_taken_e | jump_e;")],
  "pc_src sin Branch"),
]

def compilar_y_correr(dirtmp, tb, modulos):
    fuentes = [os.path.join(dirtmp, "rtl", m + ".sv") for m in modulos]
    salida = os.path.join(dirtmp, "build", tb + ".out")
    r = subprocess.run(IVERILOG + ["-s", tb, "-o", salida] + fuentes +
                       [os.path.join(dirtmp, "tb", tb + ".sv")], capture_output=True, text=True, cwd=dirtmp)
    if r.returncode != 0:
        return "ERROR-COMPILACION", (r.stderr.strip().splitlines() or [""])[0]
    r = subprocess.run(["vvp", salida], capture_output=True, text=True, cwd=dirtmp)
    m = re.search(r"pruebas: (\d+)\s+errores: (\d+)", r.stdout)
    if not m:
        return "SIN-VEREDICTO", ""
    fallos = [l.strip() for l in r.stdout.splitlines() if "FALLO" in l]
    primera = fallos[0] if fallos else ""
    if tb == "tb_segmentado" and fallos:
        # que programas delatan el defecto: [humo] [completo] [bytes] vienen del Taller 2;
        # [dep] [cargas] [saltos] [bench] son los programas dirigidos de este taller
        progs = sorted({t.strip() for f in fallos for t in re.findall(r"\[([a-z]+)\s*\]", f)})
        primera = "programas que lo delatan: " + ", ".join(progs) + "  |  " + primera
    return ("PASS" if int(m.group(2)) == 0 else "FAIL(%s)" % m.group(2)), primera

def preparar(dirtmp):
    for d in ("rtl", "tb", "prog", "tools"):
        shutil.copytree(os.path.join(RAIZ, d), os.path.join(dirtmp, d))
    os.makedirs(os.path.join(dirtmp, "build"))

def main():
    # sin mutacion: todo debe pasar (si no, el resultado de abajo no significa nada)
    with tempfile.TemporaryDirectory() as t:
        preparar(t)
        for tb, mods in PRUEBAS.items():
            res, _ = compilar_y_correr(t, tb, mods)
            if res != "PASS":
                print("El diseno SIN defectos no pasa %s (%s): arreglalo antes." % (tb, res)); sys.exit(1)
    print("Sin defectos: los cuatro testbenches pasan.\n")

    sin_detectar = 0
    for nombre, archivo, cambios, guia in MUTANTES:
        with tempfile.TemporaryDirectory() as t:
            preparar(t)
            ruta = os.path.join(t, "rtl", archivo + ".sv")
            src = open(ruta).read()
            for viejo, nuevo in cambios:
                if viejo not in src:
                    print("MUTANTE MAL ESCRITO: %s (no encuentra: %r)" % (nombre, viejo[:60])); sys.exit(2)
                src = src.replace(viejo, nuevo)
            open(ruta, "w").write(src)
            quien, ejemplo = [], ""
            for tb, mods in PRUEBAS.items():
                res, primera = compilar_y_correr(t, tb, mods)
                if res != "PASS":
                    quien.append("%s %s" % (tb, res))
                    if tb == "tb_segmentado" and primera: ejemplo = primera
                    elif not ejemplo and primera: ejemplo = primera
            estado = "DETECTADO  " if quien else "NO DETECTADO"
            if not quien: sin_detectar += 1
            print("%s %s" % (estado, nombre))
            print("    guia: %s" % guia)
            print("    lo ven: %s" % (", ".join(quien) if quien else "NINGUNA prueba"))
            if ejemplo: print("    %s" % ejemplo[:190])
    print("\n%d defectos introducidos, %d sin detectar." % (len(MUTANTES), sin_detectar))
    sys.exit(1 if sin_detectar else 0)

if __name__ == "__main__":
    main()
