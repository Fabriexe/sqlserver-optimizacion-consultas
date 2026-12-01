/* =====================================================================
   05 - Benchmark
   Ejecuta las dos versiones varias veces con los mismos parámetros,
   mide el tiempo (mejor y promedio) y verifica que los resultados sean
   EXACTAMENTE iguales. Detecta solo si los índices del paso 04 existen.

   Los tiempos dependen de la máquina: corré este script en la tuya.
   ===================================================================== */
USE OptimizacionDemo;
GO
SET NOCOUNT ON;

DECLARE @Desde        DATE        = '2024-01-01',
        @Hasta        DATE        = '2024-03-31',
        @Estado       VARCHAR(20) = 'PAGADO',
        @Top          INT         = 100,
        @Repeticiones INT         = 3;

DECLARE @ConIndices BIT =
    CASE WHEN EXISTS (SELECT 1 FROM sys.indexes
                      WHERE name = 'IX_Pedidos_Fecha'
                        AND object_id = OBJECT_ID('dbo.Pedidos'))
         THEN 1 ELSE 0 END;

DROP TABLE IF EXISTS #Lento, #Rapido, #Tiempos;

CREATE TABLE #Lento
(
    ClienteId INT, Nombre NVARCHAR(100), Provincia NVARCHAR(50),
    CantidadPedidos INT, TotalFacturado DECIMAL(38, 2), Unidades INT, TicketPromedio DECIMAL(12, 2)
);
CREATE TABLE #Rapido
(
    ClienteId INT, Nombre NVARCHAR(100), Provincia NVARCHAR(50),
    CantidadPedidos INT, TotalFacturado DECIMAL(38, 2), Unidades INT, TicketPromedio DECIMAL(12, 2)
);
CREATE TABLE #Tiempos (Version VARCHAR(10), Corrida INT, Ms INT);

DECLARE @n INT = 1, @t0 DATETIME2(7);

WHILE @n <= @Repeticiones
BEGIN
    TRUNCATE TABLE #Lento;
    SET @t0 = SYSDATETIME();
    INSERT INTO #Lento EXEC dbo.ReporteVentas_Lento @Desde = @Desde, @Hasta = @Hasta, @Estado = @Estado, @Top = @Top;
    INSERT INTO #Tiempos VALUES ('Lento', @n, DATEDIFF(MILLISECOND, @t0, SYSDATETIME()));

    TRUNCATE TABLE #Rapido;
    SET @t0 = SYSDATETIME();
    INSERT INTO #Rapido EXEC dbo.ReporteVentas_Rapido @Desde = @Desde, @Hasta = @Hasta, @Estado = @Estado, @Top = @Top;
    INSERT INTO #Tiempos VALUES ('Rapido', @n, DATEDIFF(MILLISECOND, @t0, SYSDATETIME()));

    SET @n += 1;
END;

/* ---- Verificación: los dos procedimientos devuelven lo mismo ---- */
DECLARE @Iguales BIT =
    CASE WHEN EXISTS (SELECT * FROM #Lento  EXCEPT SELECT * FROM #Rapido)
           OR EXISTS (SELECT * FROM #Rapido EXCEPT SELECT * FROM #Lento)
           OR (SELECT COUNT(*) FROM #Lento) <> (SELECT COUNT(*) FROM #Rapido)
         THEN 0 ELSE 1 END;

/* ---- Resumen ---- */
DECLARE @MejorLento  INT = (SELECT MIN(Ms) FROM #Tiempos WHERE Version = 'Lento'),
        @MejorRapido INT = (SELECT MIN(Ms) FROM #Tiempos WHERE Version = 'Rapido');

SELECT  Version,
        MIN(Ms) AS MejorMs,
        AVG(Ms) AS PromedioMs,
        MAX(Ms) AS PeorMs
FROM #Tiempos
GROUP BY Version
ORDER BY Version;

PRINT '------------------------------------------------------------';
PRINT CONCAT('Escenario: ', CASE @ConIndices WHEN 1 THEN 'CON índices (paso 04)' ELSE 'SIN índices nuevos' END);
PRINT CONCAT('Filas devueltas: ', (SELECT COUNT(*) FROM #Rapido));
PRINT CONCAT('Lento  (mejor de ', @Repeticiones, '): ', @MejorLento,  ' ms');
PRINT CONCAT('Rápido (mejor de ', @Repeticiones, '): ', @MejorRapido, ' ms');
PRINT CONCAT('Mejora: ',
             CASE WHEN @MejorRapido = 0 THEN 'más de ' + CAST(@MejorLento AS VARCHAR(20)) + 'x (rápido < 1 ms)'
                  ELSE CAST(CAST(@MejorLento * 1.0 / @MejorRapido AS DECIMAL(10, 1)) AS VARCHAR(20)) + 'x' END);
PRINT CONCAT('Resultados idénticos: ', CASE @Iguales WHEN 1 THEN 'SÍ' ELSE 'NO (revisar)' END);
PRINT '------------------------------------------------------------';

IF @Iguales = 0
    THROW 50002, 'Los procedimientos devolvieron resultados distintos.', 1;
GO
