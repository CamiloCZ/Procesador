# =============================================================================
# seg_cargas.s - El unico riesgo que el forwarding no resuelve: load-use
#
# Estado esperado al terminar:
#   (1) x6=26   lw + uso por rs1          (2) x8=26   lw + uso por rs2
#   (3) x11=42  uso por rs1 Y rs2         (4) x14=6   lw, independiente, uso
#   (5) x20=121 acumulador   (5b) x26=22 (ejecutada dos veces: 2)
#   (6) x16=5 y el beq se toma:  x29=0  x30=0
#   (7) x19=8  x21=8             lw cuya direccion viene de otro lw
#   (8) x23=42 lb + uso          (9) x25=0x01578000 lui + uso
#   Mem[0]=21  Mem[1]=5  Mem[2]=8        x31 = 1 centinela
# =============================================================================

    addi  x1, x0, 21
    sw    x1, 0(x0)             # Mem[0] = 21
    addi  x2, x0, 5
    sw    x2, 4(x0)             # Mem[1] = 5
    addi  x17, x0, 8
    sw    x17, 8(x0)            # Mem[2] = 8

    # (1) load-use por rs1
    lw    x5, 0(x0)             # 21
    add   x6, x5, x2            # 26

    # (2) load-use por rs2
    lw    x7, 4(x0)             # 5
    add   x8, x1, x7            # 26

    # (3) por los dos operandos
    lw    x9, 0(x0)             # 21
    add   x11, x9, x9           # 42

    # (4) una instruccion independiente en medio: no hay nada que parar
    lw    x12, 4(x0)            # 5
    addi  x13, x0, 1
    add   x14, x12, x13         # 6

    # (5) la dependiente es un acumulador: ejecutarla dos veces se nota
    addi  x20, x0, 100
    lw    x15, 0(x0)            # 21
    add   x20, x20, x15         # 121

    # (5b) la dependiente se escribe a si misma: ejecutarla dos veces da 2, no 22
    lw    x26, 0(x0)            # 21
    addi  x26, x26, 1           # 22

    # (6) un load seguido de un salto que lo usa
    lw    x16, 4(x0)            # 5
    beq   x16, x2, listo        # 5 == 5: se toma
    addi  x30, x0, 99           # no debe ejecutarse
    addi  x29, x0, 99           # no debe ejecutarse
listo:

    # (7) la direccion de un load viene de otro load
    lw    x19, 8(x0)            # 8
    lw    x21, 0(x19)           # Mem[8] = Mem[2] = 8

    # (8) un load de byte tambien es un load
    lb    x22, 0(x0)            # 21
    add   x23, x22, x22         # 42

    # (9) lui NO es un load: mismo resultado, y sin parada
    lui   x24, 0x00ABC
    add   x25, x24, x24         # 0x01578000

    addi  x31, x0, 1            # centinela
fin:
    beq   x0, x0, fin
