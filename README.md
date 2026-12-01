# Optimización de consultas en SQL Server: caso práctico

Un reporte de ventas que tarda segundos, y cómo bajarlo a milisegundos **sin cambiar el resultado**.

Este repositorio reproduce, con **datos 100 % ficticios**, un tipo de problema que resolví trabajando con bases de datos de gran volumen: un procedimiento almacenado escrito "como se hacía antes" que se vuelve lento a medida que la tabla crece. Incluye la versión lenta, la versión optimizada, los índices y un benchmark que **verifica automáticamente que ambas devuelven exactamente lo mismo**.

> Proyecto de portfolio de [Fabricio Espejo](https://www.linkedin.com/in/fabricio-espejo/), desarrollador full-stack especializado en SQL Server, integraciones de pagos y e-commerce.

---

## El reporte

"Top 100 clientes por facturación en un rango de fechas, para un estado de pedido", con cantidad de pedidos, total facturado, unidades vendidas y ticket promedio.

Datos generados (siempre los mismos, determinísticos):

| Tabla | Filas |
|---|---|
| Clientes | 100.000 |
| Productos | 2.000 |
| Pedidos | 1.500.000 |
| PedidoItems | ~4.500.000 |

## Los 4 problemas de la versión lenta (y cómo se resuelven)

### 1. Filtro de fechas no sargable
```sql
-- ❌ Convierte la COLUMNA a texto en cada fila: no puede usar un índice → lee la tabla entera
WHERE CONVERT(VARCHAR(8), p.Fecha, 112) BETWEEN CONVERT(VARCHAR(8), @Desde, 112) AND CONVERT(VARCHAR(8), @Hasta, 112)

-- ✅ Rango sobre la columna sin tocarla: equivalente exacto, y puede hacer un Index Seek
WHERE p.Fecha >= @DesdeDt AND p.Fecha < @HastaExcl   -- @HastaExcl = día siguiente a @Hasta
```

### 2. Conversión implícita de tipos
```sql
-- ❌ Parámetro NVARCHAR contra columna VARCHAR: SQL Server convierte la columna (CONVERT_IMPLICIT)
@Estado NVARCHAR(20)

-- ✅ Mismo tipo que la columna
@Estado VARCHAR(20)
```

### 3. Función escalar fila por fila
```sql
-- ❌ Una mini-consulta por cada pedido (decenas de miles de ejecuciones)
SUM(dbo.fn_UnidadesPedido(p.PedidoId))

-- ✅ Un solo JOIN + GROUP BY sobre los pedidos ya filtrados
SELECT pf.PedidoId, SUM(i.Cantidad) FROM PedidosFiltrados pf JOIN dbo.PedidoItems i ON ... GROUP BY pf.PedidoId
```
> En SQL Server 2019+ (nivel de compatibilidad 150 o más) el motor puede "inlinear" algunas funciones escalares y mitigar parte de este costo. Igual conviene no depender de eso.

### 4. Falta de un índice que cubra la consulta
```sql
CREATE INDEX IX_Pedidos_Fecha ON dbo.Pedidos (Fecha) INCLUDE (Estado, ClienteId, Total);
CREATE INDEX IX_PedidoItems_PedidoId ON dbo.PedidoItems (PedidoId) INCLUDE (Cantidad) WITH (DROP_EXISTING = ON);
```
Con `INCLUDE`, todo lo que el reporte necesita está en el índice: no hay que volver a la tabla (*key lookups*).

El filtro opcional `(@Estado IS NULL OR ...)` no necesita `OPTION (RECOMPILE)`: con el índice por `Fecha` el plan es el mismo (seek por rango + filtro residual) haya o no un estado, y se evita recompilar en cada llamada.

---

## Resultados

El benchmark ejecuta cada versión 3 veces, toma el mejor tiempo y **falla si los resultados no son idénticos**. Se mide en dos escenarios: con el índice original de la FK solamente, y con los índices del paso 04.

**Validación:** los scripts se ejecutaron en **SQL Server 2022** (db<>fiddle) con una versión reducida de los datos (30.000 pedidos y ~90.000 ítems, por el límite de tiempo de ese servicio). En los dos escenarios las versiones lenta y rápida devolvieron **exactamente los mismos 100 clientes con los mismos valores**.

A esa escala los tiempos son de pocas decenas de milisegundos y no son representativos: la diferencia aparece con volumen. Para medir con el volumen completo (1,5 M de pedidos) ejecutá `run.ps1` en un SQL Server propio; la salida queda en `resultados.txt`.

> SQL Server 2019+ puede "inlinear" la función escalar (Scalar UDF Inlining), lo que achica parte de la diferencia en versiones nuevas. El filtro no sargable y la falta de índice siguen obligando a leer la tabla completa.

---

## Cómo ejecutarlo

**Requisitos:** SQL Server 2016 SP1 o superior (Developer o Express sirven, ambos gratuitos) y `sqlcmd`.

```powershell
.\run.ps1                          # instancia local, autenticación de Windows
.\run.ps1 -Server ".\SQLEXPRESS"   # instancia con nombre
.\run.ps1 -SinDatos                # reutiliza los datos ya generados
```

O desde SSMS, abriendo los scripts de `sql/` en orden: `01` → `02` → `03` → `05` (sin índices) → `04` → `05` (con índices).

Para ver la diferencia en los planes de ejecución, en SSMS activá **"Incluir plan de ejecución real"** (Ctrl+M) y ejecutá:
```sql
EXEC dbo.ReporteVentas_Lento  @Desde = '2024-01-01', @Hasta = '2024-03-31', @Estado = 'PAGADO';
EXEC dbo.ReporteVentas_Rapido @Desde = '2024-01-01', @Hasta = '2024-03-31', @Estado = 'PAGADO';
```
La lenta muestra un *Scan* completo sobre `Pedidos` (y, en versiones sin inlining, la función ejecutándose por fila); la rápida, un *Index Seek* por rango sobre `IX_Pedidos_Fecha`.

## Estructura

```
sql/
├── 01_esquema.sql          Tablas, PKs, FKs e índice de la FK
├── 02_datos.sql            Generación de datos ficticios (determinística)
├── 03_procedimientos.sql   ReporteVentas_Lento vs ReporteVentas_Rapido
├── 04_indices.sql          Índices cubrientes
└── 05_benchmark.sql        Medición de tiempos + verificación de resultados idénticos
run.ps1                     Ejecuta todo en orden con sqlcmd
```

## Licencia

MIT
