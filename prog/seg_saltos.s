# =============================================================================
# seg_saltos.s - Salto tomado: las dos instrucciones de detras no dejan rastro
#
# Estado esperado al terminar:
#   (1) x4=7   x28=0   Mem[10]=0      beq tomado con operando adelantado;
#                                      las dos ranuras (un addi y un sw) mueren
#   (2) x7=0 x8=1 x9=0 x11=1 x12=0 x13=1   las seis condiciones: tomadas y no
#   (3) x22=1  x23=7  x26 par         jal + retorno con jalr (bit 0 impar);
#                                      auipc x26,0 delata un PC con el bit 0 sucio
#   (4) x24=10 x25=0                  bucle hacia atras tomado 4 veces
#   x31 = 1 centinela
# =============================================================================

    addi  x1, x0, 3
    addi  x2, x0, 3
    add   x3, x1, x0            # x3 = 3

    # (1) beq tomado; x3 le llega por forwarding. Detras, dos instrucciones
    #     VISIBLES: un addi y un sw. Ninguna debe dejar rastro
    beq   x3, x2, destino
    addi  x28, x0, 99           # ranura 1: x28 debe quedar en 0
    sw    x1, 40(x0)            # ranura 2: Mem[10] debe quedar en 0
destino:
    addi  x4, x0, 7

    # (2) las seis condiciones. Cada "tomado" se salta un addi que dejaria rastro;
    #     cada "no tomado" deja x = 1 para probar que SI se ejecuto lo de detras
    addi  x5, x0, -1            # 0xFFFFFFFF
    addi  x6, x0, 1
    blt   x5, x6, c1            # -1 < 1 con signo: se toma
    addi  x7, x0, 99
c1:
    bltu  x5, x6, c2            # 0xFFFFFFFF < 1 sin signo: NO se toma
    addi  x8, x0, 1
c2:
    bge   x6, x5, c3            # 1 >= -1 con signo: se toma
    addi  x9, x0, 99
c3:
    bgeu  x6, x5, c4            # 1 >= 0xFFFFFFFF sin signo: NO se toma
    addi  x11, x0, 1
c4:
    bne   x5, x6, c5            # distintos: se toma
    addi  x12, x0, 99
c5:
    beq   x5, x6, c6            # distintos: NO se toma
    addi  x13, x0, 1
c6:

    # (3) jal escribe PC+4 en x20; el retorno es un jalr con desplazamiento 1
    #     (el procesador pone a cero el bit 0 del destino)
    jal   x20, funcion
    addi  x22, x0, 1            # se ejecuta al VOLVER, no antes
    jal   x0, despues           # ranura 2 de la llamada: no debe ejecutarse al ir
funcion:
    addi  x23, x0, 7
    jalr  x0, 1(x20)            # vuelve a x22 = 1
despues:
    auipc x26, 0                # (3) expone el PC: con el bit 0 sin limpiar saldria impar

    # (4) salto hacia atras, tomado cuatro veces; x25 le llega adelantado
    addi  x24, x0, 0
    addi  x25, x0, 5
bucle:
    addi  x24, x24, 2
    addi  x25, x25, -1
    bne   x25, x0, bucle

    addi  x31, x0, 1            # centinela
fin:
    beq   x0, x0, fin
