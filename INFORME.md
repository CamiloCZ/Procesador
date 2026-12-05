# Informe — Taller 3: el procesador segmentado

Arquitectura de Computadores · UTP

Parte del procesador monociclo del Taller 2 (sin cambiar ninguna de sus cajas), lo corta en cinco etapas y le añade
la unidad de forwarding y la unidad de detección de riesgos. Todo se reproduce con `make todo`
(el Taller 2 y el 3) o solo con `make seg` (el Taller 3). Estado final: **86 comprobaciones del Taller 2 y 141 107
del Taller 3 en PASS, 0 errores**.

Módulos nuevos (`rtl/`): `pipe_reg.sv` (registro de segmentación con habilitación y borrado), `forwarding_unit.sv`,
`hazard_unit.sv` y `riscv_segmentado.sv` (el cableado). Los puertos y nombres de los tres módulos nuevos los elegí
yo (la guía no trae plantillas): siguen la convención de sufijos de la sección 3 en minúsculas, por ejemplo `rd_m`,
`forward_a_e`, `stall_f`.

---

## 1. Qué situaciones probé y con qué programa

Cada fila de la tabla de la sección 19 tiene un programa que la provoca y un registro que el defecto cambiaría.
Los programas están en `prog/`, se ensamblan con `tools/rvasm.py` y corren en el segmentado y en el monociclo del
Taller 2 a la vez (la referencia, «la ejecución instrucción a instrucción»): se comparan los 32 registros y 20
palabras de memoria, y además se comprueban a mano los valores clave. Lo hace `tb/tb_segmentado.sv`.

| Situación (sección 19) | Programa y bloque | Lo que se comprueba |
|---|---|---|
| Dependencia a distancia 1 y 2, por A y por B | `seg_dependencias.s` (1) y (2) | x5=110, x6=210, x8=110, x11=207 |
| Distancia 3 | `seg_dependencias.s` (3) | x13=20 (lo resuelve el banco) |
| Dos escrituras al mismo registro y una lectura | `seg_dependencias.s` (4) | x15=110 (con la prioridad invertida, 17) |
| `rd = x0` seguido de una lectura de x0 | `seg_dependencias.s` (5) | x16=3 y x18=3 (sin la condición, 15 y 19) |
| `sw` con desplazamiento = número de registro | `seg_dependencias.s` (6) | `sw x2, 24(x0)` y x24=55: x19=55 (sin RegWrite, 24) |
| Lo mismo con un `beq` no tomado | `seg_dependencias.s` (6) | su campo «rd» es x8: x25=110 (sin RegWrite, 4) |
| `lui` seguido de un uso, a distancia 1 y 2 | `seg_dependencias.s` (7), `seg_cargas.s` (9) | x27=0x12345000, x29=0xABCDE000 |
| `lw` seguido de un uso, por rs1, por rs2 y por ambos | `seg_cargas.s` (1)–(3) | x6=26, x8=26, x11=42 |
| `lw`, una independiente y el uso | `seg_cargas.s` (4) | x14=6 |
| `lw` + uso en un acumulador | `seg_cargas.s` (5) y (5b) | x20=121 y x26=22 (ejecutadas dos veces: 142 y 2) |
| `lw` seguido de `beq`, `lw` seguido de `lw`, `lb` | `seg_cargas.s` (6)–(8) | x16, x21=8, x23=42 |
| Salto tomado con dos instrucciones visibles detrás | `seg_saltos.s` (1) | las ranuras son un `addi` y un `sw`: x28=0 y Mem[10]=0 |
| Las seis condiciones, tomadas y no tomadas | `seg_saltos.s` (2) | `blt`, `bltu`, `bge`, `bgeu`, `bne`, `beq` |
| `jal`, retorno con `jalr`, bucle hacia atrás | `seg_saltos.s` (3) y (4) | x22=1, x23=7, x24=10 |
| Los tres programas del instructor | `humo`, `completo`, `bytes` | las mismas 30 comprobaciones de `tb_cpu` |

Hay dos cosas que ningún programa puede ver y por eso tienen prueba de unidad:

- **Una parada de más** (por ejemplo, comparar solo el bit 0 de `ResultSrcE`): no cambia ningún resultado. La delata
  `tb/tb_hazard.sv`, que le da `ResultSrcE = 11` con una dependencia y comprueba que no pida parar.
- **Todas las combinaciones de la tabla de cada unidad.** `tb_forwarding` prueba las 8 filas de la sección 6 por A y por
  B, los dos operandos a la vez con registros distintos, y 60 000 combinaciones pseudoaleatorias contra un modelo
  escrito aparte. `tb_hazard` prueba las 8 filas de la sección 12 y un barrido exhaustivo (4096 combinaciones).
  `tb_pipe_reg` prueba habilitación, borrado, su prioridad y el ancho parametrizable.

**¿Las pruebas buscan de verdad?** `make mutantes` (`tools/mutantes.py`) introduce, de uno en uno, **20 defectos**
(los nueve de la sección 19 y otros) sobre una copia del diseño y anota quién los detecta. Resultado: **20 de 20
detectados**. Los defectos de la tabla de la sección 19 los delatan programas dirigidos; el de «solo el bit 0 de `ResultSrcE`»
lo delata únicamente `tb_hazard`, como avisa la guía, porque una parada de más no cambia ningún resultado.

---

## 2. Qué salió mal por el camino y cómo lo encontré

1. **El banco de registros no hace lo que dice la guía.** La sección 5 da por hecho que el banco escribe en el primer
   medio ciclo, de modo que una lectura en ID y la escritura de WB en el mismo ciclo ya entregan el valor nuevo
   (distancia 3). Al leer `register_file.sv`, escribe en el flanco de **subida**: con ese banco, la distancia 3 lee el
   valor viejo. Lo vi antes de escribir el procesador, y lo confirmé después con un defecto de prueba (usar el reloj
   normal): falla `completo`, `cargas`, `dep` y `bench`. Lo resolví sin tocar el módulo: la instancia `rf` recibe el
   reloj invertido, así que escribe en el flanco de bajada, a mitad del ciclo de WB.
2. **Errores de compilación del propio cableado.** Conté mal los anchos de dos registros de segmentación (143 y 103
   bits cuando eran 140 y 104) y el compilador avisó del relleno de bits. Además, usar la constante `RES_MEM` del paquete
   dentro de la conexión de un puerto la tomaba por un cable implícito: se escribe `riscv_pkg::RES_MEM`.
3. **Mi primera prueba de saltos tenía un agujero.** La prueba de mutaciones dio 19 de 20: el defecto «`jalr` no pone a
   cero el bit 0 del destino» no lo detectaba ningún programa, porque la memoria de instrucciones ignora los dos bits
   bajos de la dirección y el PC impar ejecuta las mismas instrucciones. Añadí `auipc x26, 0` tras el retorno, que
   expone el PC, y una comprobación de que su bit 0 es cero.
4. **Mi primera prueba de cargas tampoco detectaba «parar sin burbuja».** Con el acumulador `add x20, x20, x15` la
   copia ejecutada de más recalcula el mismo valor correcto por forwarding, así que el resultado coincide. Añadí
   `addi x26, x26, 1` justo después de un `lw x26` (bloque 5b): ejecutada dos veces da 2 en vez de 22.
5. **Un error en una prueba, no en el diseño.** En `tb_hazard` esperé que `lw` hacia x0 seguido de una lectura de x0
   no parara, pero la condición de la guía no excluye x0 y sí para. Corregí la prueba, no el módulo: es una parada de
   más, siempre correcta.
6. **Dos decisiones de diseño que conviene dejar dichas.**
   - La unidad de control del Taller 2 calcula `pc_src` con las banderas de la ALU, que en un pipeline aparecen una
     etapa después. La dejé sin cambios (banderas atadas a 0, `pc_src` sin usar) y la condición de los seis saltos se
     repite en EX con `funct3E`.
   - La tabla de la sección 2 pide llevar PC+4 hasta MEM/WB y el destino del salto hasta EX/MEM, pero la sección 8
     pide mover el multiplexor de `ResultSrc` a EX y el salto se resuelve en EX. Los dos campos viajan, como pide la
     tabla, pero ya no se consumen; el valor definitivo de `rd` es `ResultE`.

---

## 3. Ciclos: segmentado contra monociclo

Programa `seg_bench.s` (llena 16 palabras con un bucle y las suma con otro; 135 instrucciones ejecutadas). Se cuentan los
ciclos hasta que la última instrucción útil queda escrita, con el mismo criterio en los dos procesadores:

| Procesador | Ciclos |
|---|---|
| Monociclo (Taller 2) | 136 |
| Segmentado | 215 |

El segmentado necesita **79 ciclos más**, y se explican exactamente: 16 paradas load-use (el bucle de suma tiene un
`lw` seguido de su uso en cada vuelta), 60 ciclos por los 30 saltos hacia atrás tomados (dos ciclos cada uno) y 3 del
llenado del pipeline. En ciclos el segmentado es más lento en este programa (CPI de 1,59 frente a 1,0). Su ventaja
no está en el número de ciclos sino en la **duración de cada uno**: el reloj ya no tiene que cubrir las cinco etapas
seguidas, solo la más lenta. El simulador no tiene retardos, así que eso no se puede medir aquí; lo que sí se puede decir es que
el segmentado gana siempre que su periodo de reloj sea menor que 136/215 ≈ 0,63 veces el del monociclo.
