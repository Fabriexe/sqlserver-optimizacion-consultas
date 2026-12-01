/* =====================================================================
   04 - Índices
   1) Índice por Fecha que "cubre" la consulta: incluye las columnas que
      el reporte necesita, así no hay que volver a la tabla (key lookups).
   2) El índice de la FK de items pasa a incluir Cantidad, para que sumar
      las unidades se resuelva sólo leyendo el índice.
   ===================================================================== */
USE OptimizacionDemo;
GO
SET NOCOUNT ON;

IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'IX_Pedidos_Fecha' AND object_id = OBJECT_ID('dbo.Pedidos'))
BEGIN
    CREATE INDEX IX_Pedidos_Fecha
        ON dbo.Pedidos (Fecha)
        INCLUDE (Estado, ClienteId, Total);
END;

CREATE INDEX IX_PedidoItems_PedidoId
    ON dbo.PedidoItems (PedidoId)
    INCLUDE (Cantidad)
    WITH (DROP_EXISTING = ON);
GO

PRINT 'Índices creados.';
GO
