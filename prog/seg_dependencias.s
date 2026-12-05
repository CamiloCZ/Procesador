# =============================================================================
# seg_dependencias.s - Riesgos de datos que resuelve la unidad de forwarding
#
# Cada bloque provoca UNO de los defectos de la tabla de la seccion 19 de la guia
# y deja en un registro un valor que el defecto cambiaria.
#
# Estado esperado al terminar (el procesador de referencia es el monociclo):
#   (1) x4=10  x5=110  x6=210          distancia 1, por A y por B
#   (2) x8=110 x11=207                 distancia 2, por A y por B
#   (3) x13=20                         distancia 3 (la resuelve el banco)
#   (4) x15=110                        dos escrituras a x14 y una lectura
#   (5) x16=3  x18=3  x17=0  x0=0      escribir x0 y leer x0
#   (6) x19=55 x25=110                 sw / beq cuyo campo "rd" es un registro real
#   (7) x27=0x12345000 x29=0xABCDE000  lui seguido de un uso de su rd
#   (8) Mem[3]=10  Mem[4]=10  Mem[6]=3 dato del store adelantado
#   x31 = 1 centinela: se escribe en la ULTIMA instruccion util
# =============================================================================

    addi  x1, x0, 7
    addi  x2, x0, 3
    addi  x3, x0, 100

    # (1) distancia 1, por el operando A y por el operando B
    add   x4, x1, x2            # x4 = 10
    add   x5, x4, x3            # A a distancia 1 (de EX/MEM): 110
    add   x6, x3, x5            # B a distancia 1 (de EX/MEM): 210

    # (2) distancia 2, por A y por B
    add   x7, x1, x2            # x7 = 10
    addi  x20, x0, 1            # independiente
    add   x8, x7, x3            # A a distancia 2 (de MEM/WB): 110
    add   x9, x1, x3            # x9 = 107
    addi  x21, x0, 2            # independiente
    add   x11, x3, x9           # B a distancia 2 (de MEM/WB): 207

    # (3) distancia 3: el banco escribe a mitad de ciclo y ya entrega el valor nuevo
    add   x12, x1, x2           # x12 = 10
    addi  x22, x0, 3
    addi  x23, x0, 4
    add   x13, x12, x12         # 20

    # (4) dos escrituras seguidas al mismo registro y despues una lectura:
    #     gana la mas cercana. Con la prioridad invertida x15 saldria 17
    add   x14, x1, x2           # x14 = 10
    add   x14, x3, x2           # x14 = 103
    add   x15, x14, x1          # 110

    # (5) rd = x0: el resultado se descarta y x0 sigue valiendo cero
    addi  x0, x1, 5             # "escribe" 12 en x0
    add   x16, x0, x2           # por A: 3        (sin la condicion rs != 0: 15)
    addi  x0, x1, 9             # "escribe" 16 en x0
    add   x18, x2, x0           # por B: 3        (sin la condicion rs != 0: 19)
    addi  x0, x0, 0             # el nop canonico
    add   x17, x0, x0           # 0

    # (6) instrucciones que NO escriben registro pero cuyos bits 11..7 parecen un rd
    addi  x24, x0, 55           # x24 = 55
    sw    x2, 24(x0)            # sus bits 11..7 valen 24: el "rd" aparente es x24
    add   x19, x24, x0          # 55   (sin RegWrite: 24, la direccion del store)
    beq   x1, x2, nulo          # 7 != 3: NO se toma. Desplazamiento 8 -> campo "rd" = x8
    add   x25, x8, x0           # 110  (sin RegWrite: 4, el resultado de la resta del beq)
nulo:
    nop

    # (7) lui seguido de un uso de su rd: EX/MEM debe llevar el inmediato
    lui   x26, 0x12345
    add   x27, x26, x0          # distancia 1: 0x12345000
    lui   x28, 0xABCDE
    addi  x22, x0, 1            # independiente
    add   x29, x28, x0          # distancia 2: 0xABCDE000

    # (8) el dato de un store tambien se adelanta
    add   x30, x1, x2           # x30 = 10
    sw    x30, 12(x0)           # rs2 del store a distancia 1: Mem[3] = 10
    lw    x20, 12(x0)           # x20 = 10
    sw    x20, 16(x0)           # dato recien cargado: Mem[4] = 10

    addi  x31, x0, 1            # centinela
fin:
    beq   x0, x0, fin
