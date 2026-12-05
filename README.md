# Taller 3 — Procesador RV32I segmentado

Arquitectura de Computadores · Universidad Tecnológica de Pereira
Autor: [tu nombre]

Procesador RISC-V (RV32I) de cinco etapas (IF, ID, EX, MEM, WB), construido a
partir del monociclo del Taller 2, con unidad de forwarding y unidad de
detección de riesgos.

## Contenido

- `rtl/`: módulos en SystemVerilog. Los nuevos son `pipe_reg.sv`,
  `forwarding_unit.sv`, `hazard_unit.sv` y `riscv_segmentado.sv`.
- `tb/`: testbenches auto-comprobables.
- `prog/`: programas de prueba en ensamblador (`seg_*.s`).
- `tools/`: el ensamblador `rvasm.py` y `mutantes.py`.
- `INFORME.md`: situaciones probadas, problemas encontrados y conteo de ciclos.

## Cómo probarlo

Requiere Icarus Verilog (`iverilog`) y Python 3.

    make todo        # Taller 2 y Taller 3
    make seg         # solo el Taller 3
    make mutantes    # introduce defectos a propósito y comprueba que se detectan

Resultado esperado: todos los testbenches terminan en `PASS`.
