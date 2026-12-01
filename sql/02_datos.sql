/* =====================================================================
   02 - Datos ficticios
   Genera datos de forma determinística (siempre los mismos):
     100.000 clientes · 2.000 productos · 1.500.000 pedidos · ~4.500.000 items (en promedio 3 por pedido)
   Tarda unos minutos según la máquina.
   Todos los datos son inventados (no hay datos reales de ningún cliente).
   ===================================================================== */
USE OptimizacionDemo;
GO
SET NOCOUNT ON;

DECLARE @Clientes  INT = 100000,
        @Productos INT = 2000,
        @Pedidos   INT = 1500000;

/* Los valores "aleatorios" salen de un hash MD5 de cada número: son siempre
   los mismos en cada ejecución (determinísticos) y están bien distribuidos. */

/* Tabla de números (tally) a partir de vistas del sistema. */
DROP TABLE IF EXISTS #Numeros;
SELECT TOP (@Pedidos) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS INT) AS i
INTO #Numeros
FROM sys.all_objects AS a
CROSS JOIN sys.all_objects AS b;

IF (SELECT COUNT(*) FROM #Numeros) < @Pedidos
    THROW 50001, 'No se pudieron generar suficientes números para los pedidos.', 1;

PRINT 'Insertando clientes...';
INSERT INTO dbo.Clientes (ClienteId, Nombre, Email, Provincia, FechaAlta)
SELECT  n.i,
        CONCAT(N'Cliente ', n.i),
        CONCAT('cliente', n.i, '@ejemplo.com'),
        CHOOSE(1 + ABS(CAST(CAST(HASHBYTES('MD5', CONCAT('prov', n.i)) AS BINARY(4)) AS INT) % 8),
               N'Buenos Aires', N'Córdoba', N'Santa Fe', N'Mendoza',
               N'Tucumán', N'Salta', N'Neuquén', N'Entre Ríos'),
        DATEADD(DAY, ABS(CAST(CAST(HASHBYTES('MD5', CONCAT('alta', n.i)) AS BINARY(4)) AS INT) % 1500), CAST('2021-01-01' AS DATE))
FROM #Numeros AS n
WHERE n.i <= @Clientes;

PRINT 'Insertando productos...';
INSERT INTO dbo.Productos (ProductoId, Nombre, Precio)
SELECT  n.i,
        CONCAT(N'Producto ', n.i),
        CAST(500 + ABS(CAST(CAST(HASHBYTES('MD5', CONCAT('precio', n.i)) AS BINARY(4)) AS INT) % 99500) AS DECIMAL(10, 2))
FROM #Numeros AS n
WHERE n.i <= @Productos;

PRINT 'Insertando pedidos...';
INSERT INTO dbo.Pedidos (PedidoId, ClienteId, Fecha, Estado, Canal, Total)
SELECT  n.i,
        1 + ABS(CAST(CAST(HASHBYTES('MD5', CONCAT('cli', n.i)) AS BINARY(4)) AS INT) % @Clientes),
        -- 2023-01-01 + hasta 3 años (1.576.800 minutos)
        DATEADD(MINUTE, ABS(CAST(CAST(HASHBYTES('MD5', CONCAT('fecha', n.i)) AS BINARY(4)) AS INT) % 1576800), CAST('2023-01-01' AS DATETIME2(0))),
        CHOOSE(1 + ABS(CAST(CAST(HASHBYTES('MD5', CONCAT('estado', n.i)) AS BINARY(4)) AS INT) % 10),
               'PAGADO', 'PAGADO', 'PAGADO', 'PAGADO',
               'ENVIADO', 'ENVIADO', 'ENVIADO',
               'PENDIENTE', 'PENDIENTE', 'CANCELADO'),
        CHOOSE(1 + ABS(CAST(CAST(HASHBYTES('MD5', CONCAT('canal', n.i)) AS BINARY(4)) AS INT) % 3), 'WEB', 'MERCADOLIBRE', 'TIENDANUBE'),
        0
FROM #Numeros AS n;

PRINT 'Insertando items (1 a 5 por pedido)...';
INSERT INTO dbo.PedidoItems (PedidoId, ProductoId, Cantidad, PrecioUnitario)
SELECT  p.PedidoId,
        pr.ProductoId,
        r.Cantidad,
        pr.Precio
FROM dbo.Pedidos AS p
JOIN (VALUES (1), (2), (3), (4), (5)) AS v (k)
     ON v.k <= 1 + ABS(CAST(CAST(HASHBYTES('MD5', CONCAT('items', p.PedidoId)) AS BINARY(4)) AS INT) % 5)
CROSS APPLY (SELECT 1 + ABS(CAST(CAST(HASHBYTES('MD5', CONCAT('prod', p.PedidoId, '-', v.k)) AS BINARY(4)) AS INT) % @Productos) AS ProductoId,
                    1 + ABS(CAST(CAST(HASHBYTES('MD5', CONCAT('cant', p.PedidoId, '-', v.k)) AS BINARY(4)) AS INT) % 4)          AS Cantidad) AS r
JOIN dbo.Productos AS pr
     ON pr.ProductoId = r.ProductoId;

PRINT 'Calculando el total de cada pedido...';
UPDATE p
SET    p.Total = t.Total
FROM   dbo.Pedidos AS p
JOIN  (SELECT PedidoId, SUM(Cantidad * PrecioUnitario) AS Total
       FROM dbo.PedidoItems
       GROUP BY PedidoId) AS t
       ON t.PedidoId = p.PedidoId;

PRINT 'Actualizando estadísticas...';
UPDATE STATISTICS dbo.Clientes;
UPDATE STATISTICS dbo.Productos;
UPDATE STATISTICS dbo.Pedidos;
UPDATE STATISTICS dbo.PedidoItems;

SELECT 'Clientes' AS Tabla, COUNT(*) AS Filas FROM dbo.Clientes
UNION ALL SELECT 'Productos',   COUNT(*) FROM dbo.Productos
UNION ALL SELECT 'Pedidos',     COUNT(*) FROM dbo.Pedidos
UNION ALL SELECT 'PedidoItems', COUNT(*) FROM dbo.PedidoItems;
GO
