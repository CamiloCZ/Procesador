# =============================================================================
# seg_bench.s - Programa para contar ciclos: monociclo contra segmentado
#
# Llena 16 palabras con 1..16 (bucle con sw) y las suma (bucle con lw + uso
# inmediato: una parada por iteracion). Los dos bucles terminan con un salto
# hacia atras tomado.
#
# Estado esperado: x4 = 136   Mem[16] = 136   x31 = 1 centinela
# =============================================================================

    addi  x1, x0, 0             # desplazamiento en bytes
    addi  x2, x0, 64            # limite: 16 palabras
    addi  x3, x0, 1             # valor
llenar:
    sw    x3, 0(x1)
    addi  x3, x3, 1
    addi  x1, x1, 4
    blt   x1, x2, llenar

    addi  x1, x0, 0
    addi  x4, x0, 0             # suma
sumar:
    lw    x5, 0(x1)
    add   x4, x4, x5            # load-use: una parada por iteracion
    addi  x1, x1, 4
    blt   x1, x2, sumar

    sw    x4, 64(x0)            # Mem[16] = 136
    addi  x31, x0, 1            # centinela
fin:
    beq   x0, x0, fin
