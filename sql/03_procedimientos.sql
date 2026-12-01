/* =====================================================================
   03 - Procedimientos: versión LENTA vs versión RÁPIDA
   Mismo reporte, mismos resultados:
     "Top N clientes por facturación en un rango de fechas y un estado"
   ===================================================================== */
USE OptimizacionDemo;
GO

/* ---------------------------------------------------------------------
   Función escalar usada por la versión lenta.
   Problema: se ejecuta UNA VEZ POR FILA (miles de mini-consultas) y,
   en versiones anteriores a SQL Server 2019 (o con compatibilidad < 150),
   además impide que el plan use paralelismo.
   --------------------------------------------------------------------- */
CREATE OR ALTER FUNCTION dbo.fn_UnidadesPedido (@PedidoId INT)
RETURNS INT
AS
BEGIN
    RETURN (SELECT ISNULL(SUM(Cantidad), 0)
            FROM dbo.PedidoItems
            WHERE PedidoId = @PedidoId);
END;
GO

/* ---------------------------------------------------------------------
   VERSIÓN LENTA (código "legacy" típico)
   1) Filtro de fechas NO SARGABLE: convierte la columna a texto, así que
      SQL Server no puede usar un índice sobre Fecha y lee toda la tabla.
   2) Conversión implícita: @Estado es NVARCHAR y la columna es VARCHAR,
      entonces se convierte la COLUMNA en cada fila (CONVERT_IMPLICIT).
   3) Función escalar fila por fila para las unidades.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.ReporteVentas_Lento
    @Desde  DATE,
    @Hasta  DATE,
    @Estado NVARCHAR(20) = NULL,
    @Top    INT          = 100
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP (@Top)
            c.ClienteId,
            c.Nombre,
            c.Provincia,
            COUNT(*)                                     AS CantidadPedidos,
            SUM(p.Total)                                 AS TotalFacturado,
            SUM(dbo.fn_UnidadesPedido(p.PedidoId))       AS Unidades,
            CAST(SUM(p.Total) / COUNT(*) AS DECIMAL(12, 2)) AS TicketPromedio
    FROM dbo.Pedidos  AS p
    JOIN dbo.Clientes AS c
         ON c.ClienteId = p.ClienteId
    WHERE CONVERT(VARCHAR(8), p.Fecha, 112) BETWEEN CONVERT(VARCHAR(8), @Desde, 112)
                                                AND CONVERT(VARCHAR(8), @Hasta, 112)
      AND (@Estado IS NULL OR p.Estado = @Estado)
    GROUP BY c.ClienteId, c.Nombre, c.Provincia
    ORDER BY TotalFacturado DESC, c.ClienteId;
END;
GO

/* ---------------------------------------------------------------------
   VERSIÓN RÁPIDA
   1) Rango SARGABLE: Fecha >= @Desde AND Fecha < día siguiente a @Hasta
      (equivalente exacto al BETWEEN por día, pero puede usar un índice).
   2) @Estado con el MISMO tipo que la columna (VARCHAR): sin conversión.
   3) Unidades calculadas con un JOIN + GROUP BY (basado en conjuntos),
      en lugar de una función por fila.
   4) Primero se reduce a los pedidos del rango y recién después se
      agrupa y se une con Clientes (sólo para el Top N).
   Nota: el filtro opcional (@Estado IS NULL OR ...) no necesita
   OPTION (RECOMPILE): con el índice por Fecha, el plan es el mismo
   (seek por rango + filtro residual) haya o no un estado, y así se
   evita recompilar en cada llamada.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.ReporteVentas_Rapido
    @Desde  DATE,
    @Hasta  DATE,
    @Estado VARCHAR(20) = NULL,
    @Top    INT         = 100
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @DesdeDt     DATETIME2(0) = CAST(@Desde AS DATETIME2(0)),
            @HastaExcl   DATETIME2(0) = DATEADD(DAY, 1, CAST(@Hasta AS DATETIME2(0)));

    WITH PedidosFiltrados AS
    (
        SELECT p.PedidoId, p.ClienteId, p.Total
        FROM dbo.Pedidos AS p
        WHERE p.Fecha >= @DesdeDt
          AND p.Fecha <  @HastaExcl
          AND (@Estado IS NULL OR p.Estado = @Estado)
    ),
    UnidadesPorPedido AS
    (
        SELECT pf.PedidoId, SUM(i.Cantidad) AS Unidades
        FROM PedidosFiltrados AS pf
        JOIN dbo.PedidoItems  AS i
             ON i.PedidoId = pf.PedidoId
        GROUP BY pf.PedidoId
    ),
    PorCliente AS
    (
        SELECT  pf.ClienteId,
                COUNT(*)                   AS CantidadPedidos,
                SUM(pf.Total)              AS TotalFacturado,
                SUM(ISNULL(u.Unidades, 0)) AS Unidades
        FROM PedidosFiltrados AS pf
        LEFT JOIN UnidadesPorPedido AS u
             ON u.PedidoId = pf.PedidoId
        GROUP BY pf.ClienteId
    )
    SELECT TOP (@Top)
            c.ClienteId,
            c.Nombre,
            c.Provincia,
            pc.CantidadPedidos,
            pc.TotalFacturado,
            pc.Unidades,
            CAST(pc.TotalFacturado / pc.CantidadPedidos AS DECIMAL(12, 2)) AS TicketPromedio
    FROM PorCliente   AS pc
    JOIN dbo.Clientes AS c
         ON c.ClienteId = pc.ClienteId
    ORDER BY pc.TotalFacturado DESC, c.ClienteId;
END;
GO

PRINT 'Procedimientos creados.';
GO
