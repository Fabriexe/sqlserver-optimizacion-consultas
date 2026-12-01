/* =====================================================================
   01 - Esquema
   Crea la base OptimizacionDemo con un modelo típico de e-commerce.
   Punto de partida "realista": PKs y FKs, el índice de la FK de items,
   pero SIN índice para buscar pedidos por fecha.
   Se puede volver a ejecutar: borra y recrea las tablas.
   ===================================================================== */
SET NOCOUNT ON;

IF DB_ID(N'OptimizacionDemo') IS NULL
BEGIN
    CREATE DATABASE OptimizacionDemo;
END;
GO

ALTER DATABASE OptimizacionDemo SET RECOVERY SIMPLE;
GO

USE OptimizacionDemo;
GO

DROP PROCEDURE IF EXISTS dbo.ReporteVentas_Lento;
DROP PROCEDURE IF EXISTS dbo.ReporteVentas_Rapido;
DROP FUNCTION  IF EXISTS dbo.fn_UnidadesPedido;
DROP TABLE IF EXISTS dbo.PedidoItems;
DROP TABLE IF EXISTS dbo.Pedidos;
DROP TABLE IF EXISTS dbo.Productos;
DROP TABLE IF EXISTS dbo.Clientes;
GO

CREATE TABLE dbo.Clientes
(
    ClienteId  INT            NOT NULL CONSTRAINT PK_Clientes PRIMARY KEY,
    Nombre     NVARCHAR(100)  NOT NULL,
    Email      VARCHAR(150)   NOT NULL,
    Provincia  NVARCHAR(50)   NOT NULL,
    FechaAlta  DATE           NOT NULL
);

CREATE TABLE dbo.Productos
(
    ProductoId INT            NOT NULL CONSTRAINT PK_Productos PRIMARY KEY,
    Nombre     NVARCHAR(100)  NOT NULL,
    Precio     DECIMAL(10, 2) NOT NULL
);

CREATE TABLE dbo.Pedidos
(
    PedidoId   INT            NOT NULL CONSTRAINT PK_Pedidos PRIMARY KEY,
    ClienteId  INT            NOT NULL CONSTRAINT FK_Pedidos_Clientes REFERENCES dbo.Clientes (ClienteId),
    Fecha      DATETIME2(0)   NOT NULL,
    Estado     VARCHAR(20)    NOT NULL,   -- VARCHAR a propósito: ver la conversión implícita en el SP lento
    Canal      VARCHAR(20)    NOT NULL,
    Total      DECIMAL(14, 2) NOT NULL
);

CREATE TABLE dbo.PedidoItems
(
    PedidoItemId   BIGINT IDENTITY(1, 1) NOT NULL CONSTRAINT PK_PedidoItems PRIMARY KEY,
    PedidoId       INT            NOT NULL CONSTRAINT FK_PedidoItems_Pedidos   REFERENCES dbo.Pedidos (PedidoId),
    ProductoId     INT            NOT NULL CONSTRAINT FK_PedidoItems_Productos REFERENCES dbo.Productos (ProductoId),
    Cantidad       INT            NOT NULL,
    PrecioUnitario DECIMAL(10, 2) NOT NULL
);

-- Índice de la FK (lo que normalmente ya existe en un sistema en producción).
CREATE INDEX IX_PedidoItems_PedidoId ON dbo.PedidoItems (PedidoId);
GO

PRINT 'Esquema creado.';
GO
