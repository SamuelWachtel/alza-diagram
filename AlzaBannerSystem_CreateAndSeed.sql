/* =========================================================
   Alza Banner System — vytvoreni databaze + seed dat
   Genrováno podle: a) Diagram/AlzaUML.drawio
   ========================================================= */

-- =========================================================
-- 1. DATABASE
-- =========================================================
IF EXISTS (SELECT 1 FROM sys.databases WHERE name = 'AlzaBannerSystem')
BEGIN
    ALTER DATABASE AlzaBannerSystem SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE AlzaBannerSystem;
END
GO

CREATE DATABASE AlzaBannerSystem;
GO

USE AlzaBannerSystem;
GO

-- =========================================================
-- 2. TABULKY
-- =========================================================

CREATE TABLE Web (
    Id      UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    Name    NVARCHAR(200)    NOT NULL,
    CONSTRAINT CK_Web_Name_NotEmpty CHECK (LEN(Name) > 0)
);
GO

CREATE TABLE Resolution (
    Id      UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    Width   INT NOT NULL,
    Height  INT NOT NULL,
    CONSTRAINT UQ_Resolution_WidthHeight UNIQUE (Width, Height),
    CONSTRAINT CK_Resolution_Width_Positive  CHECK (Width  > 0),
    CONSTRAINT CK_Resolution_Height_Positive CHECK (Height > 0)
);
GO

CREATE TABLE Banner (
    Id            UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    ResolutionId  UNIQUEIDENTIFIER NOT NULL REFERENCES Resolution(Id),
    Name          NVARCHAR(200)    NOT NULL,
    CONSTRAINT CK_Banner_Name_NotEmpty CHECK (LEN(Name) > 0)
);
GO

CREATE TABLE Campaign (
    Id      UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    Name    NVARCHAR(200)    NOT NULL,
    CONSTRAINT CK_Campaign_Name_NotEmpty CHECK (LEN(Name) > 0)
);
GO

CREATE TABLE BannerPosition (
    Id            UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    WebId         UNIQUEIDENTIFIER NOT NULL REFERENCES Web(Id),
    ResolutionId  UNIQUEIDENTIFIER NOT NULL REFERENCES Resolution(Id),
    PriceType     VARCHAR(10)      NOT NULL,
    PriceAmount   DECIMAL(10,2)    NOT NULL,
    CONSTRAINT CK_BannerPosition_PriceType          CHECK (PriceType IN ('Day', 'Click')),
    CONSTRAINT CK_BannerPosition_PriceAmount_Positive CHECK (PriceAmount > 0)
);
GO

CREATE TABLE CampaignPlacement (
    Id                UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    CampaignId        UNIQUEIDENTIFIER NOT NULL REFERENCES Campaign(Id),
    BannerId          UNIQUEIDENTIFIER NOT NULL REFERENCES Banner(Id),
    BannerPositionId  UNIQUEIDENTIFIER NOT NULL REFERENCES BannerPosition(Id),
    ValidFrom         DATETIME2 NOT NULL,
    ValidTo           DATETIME2 NOT NULL,
    CONSTRAINT CK_CampaignPlacement_ValidPeriod CHECK (ValidFrom < ValidTo)
);
GO

CREATE TABLE Click (
    Id                    UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    CampaignPlacementId   UNIQUEIDENTIFIER NOT NULL REFERENCES CampaignPlacement(Id),
    ClickedAt             DATETIME2 NOT NULL
);
GO

CREATE TABLE Customer (
    Id          UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    FirstName   NVARCHAR(100) NOT NULL,
    LastName    NVARCHAR(100) NOT NULL,
    Email       NVARCHAR(320) NOT NULL,
    CONSTRAINT UQ_Customer_Email UNIQUE (Email),
    CONSTRAINT CK_Customer_FirstName_NotEmpty CHECK (LEN(FirstName) > 0),
    CONSTRAINT CK_Customer_LastName_NotEmpty  CHECK (LEN(LastName)  > 0),
    CONSTRAINT CK_Customer_Email_NotEmpty     CHECK (LEN(Email)     > 0)
    -- REGEXP_LIKE(Email, '^[^@\s]+@[^@\s]+\.[^@\s]+$') by slo doplnit na SQL Server 2025 / Azure SQL
);
GO

CREATE TABLE [Order] (
    Id          UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    CustomerId  UNIQUEIDENTIFIER NOT NULL REFERENCES Customer(Id),
    ClickId     UNIQUEIDENTIFIER NULL     REFERENCES Click(Id),
    OrderDate   DATETIME2     NOT NULL,
    Price       DECIMAL(10,2) NOT NULL,
    Margin      DECIMAL(10,2) NOT NULL,
    CONSTRAINT CK_Order_Price_Positive      CHECK (Price > 0),
    CONSTRAINT CK_Order_Margin_LessThanPrice CHECK (Margin < Price)
);
GO

-- Filtered unique index, ne table-level UNIQUE constraint:
-- SQL Server (na rozdil od Postgresu/Oraclu) povoli v UNIQUE constraintu jen JEDNU NULL hodnotu,
-- ne libovolny pocet. Bez filtru "WHERE ClickId IS NOT NULL" by druhy organicky Order (ClickId = NULL)
-- shodil constraint violation, presne jak se to stalo.
CREATE UNIQUE INDEX UQ_Order_ClickId ON [Order](ClickId) WHERE ClickId IS NOT NULL;
GO

-- =========================================================
-- 3. TRIGGERY
-- =========================================================

CREATE TRIGGER trg_CampaignPlacement_CheckResolution
ON CampaignPlacement
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN Banner b          ON b.Id  = i.BannerId
        JOIN BannerPosition bp ON bp.Id = i.BannerPositionId
        WHERE b.ResolutionId <> bp.ResolutionId
    )
    BEGIN
        RAISERROR('Banner a BannerPosition musi mit stejne rozliseni.', 16, 1);
        ROLLBACK TRANSACTION;
    END
END;
GO

CREATE TRIGGER trg_Banner_PreventResolutionMismatch
ON Banner
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN CampaignPlacement cp ON cp.BannerId = i.Id
        JOIN BannerPosition bp    ON bp.Id = cp.BannerPositionId
        WHERE bp.ResolutionId <> i.ResolutionId
    )
    BEGIN
        RAISERROR('Nelze zmenit rozliseni banneru, existuje aktivni placement s jinou pozici.', 16, 1);
        ROLLBACK TRANSACTION;
    END
END;
GO

CREATE TRIGGER trg_BannerPosition_PreventResolutionMismatch
ON BannerPosition
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN CampaignPlacement cp ON cp.BannerPositionId = i.Id
        JOIN Banner b             ON b.Id = cp.BannerId
        WHERE b.ResolutionId <> i.ResolutionId
    )
    BEGIN
        RAISERROR('Nelze zmenit rozliseni pozice, existuje aktivni placement s jinym bannerem.', 16, 1);
        ROLLBACK TRANSACTION;
    END
END;
GO

CREATE TRIGGER trg_Resolution_PreventDimensionChange
ON Resolution
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF UPDATE(Width) OR UPDATE(Height)
    BEGIN
        RAISERROR('Width/Height u existujiciho Resolution nelze menit — vytvor novy radek.', 16, 1);
        ROLLBACK TRANSACTION;
    END
END;
GO

-- =========================================================
-- 4. INDEXY
-- =========================================================

CREATE INDEX IX_Banner_ResolutionId               ON Banner(ResolutionId);
CREATE INDEX IX_BannerPosition_WebId               ON BannerPosition(WebId);
CREATE INDEX IX_BannerPosition_ResolutionId         ON BannerPosition(ResolutionId);
CREATE INDEX IX_CampaignPlacement_CampaignId        ON CampaignPlacement(CampaignId);
CREATE INDEX IX_CampaignPlacement_BannerId          ON CampaignPlacement(BannerId);
CREATE INDEX IX_CampaignPlacement_BannerPositionId  ON CampaignPlacement(BannerPositionId);
CREATE INDEX IX_Click_CampaignPlacementId_ClickedAt ON Click(CampaignPlacementId, ClickedAt);
CREATE INDEX IX_Order_CustomerId_OrderDate          ON [Order](CustomerId, OrderDate);
GO

-- =========================================================
-- 5. SEED DATA
--    4 Web, 5 Resolution, 8 Banner, 3 Campaign, 10 BannerPosition,
--    12 CampaignPlacement, 17 Click, 10 Customer, 8 Order = 77 radku
--
--    Pozn.: pouzity explicitni literaly GUID (ne DECLARE promenne).
--    DECLARE plati jen v ramci jednoho batch — pokud tvuj klient
--    posila kazdy INSERT na server samostatne, promenna vypadne
--    ze scope mezi DECLARE a INSERT. Literaly tenhle problem
--    obchazi uplne, bez ohledu na to, jak klient batching resi.
-- =========================================================

INSERT INTO Web (Id, Name) VALUES
('10000000-0000-0000-0000-000000000001', N'seznam.cz'),
('10000000-0000-0000-0000-000000000002', N'heureka.cz'),
('10000000-0000-0000-0000-000000000003', N'idnes.cz'),
('10000000-0000-0000-0000-000000000004', N'novinky.cz');

INSERT INTO Resolution (Id, Width, Height) VALUES
('20000000-0000-0000-0000-000000000001', 300, 250),
('20000000-0000-0000-0000-000000000002', 728, 90),
('20000000-0000-0000-0000-000000000003', 160, 600),
('20000000-0000-0000-0000-000000000004', 320, 50),
('20000000-0000-0000-0000-000000000005', 970, 250);

INSERT INTO Banner (Id, ResolutionId, Name) VALUES
('30000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', N'Leto slevy 300x250'),
('30000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000002', N'Leto slevy 728x90'),
('30000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000001', N'Black Friday 300x250'),
('30000000-0000-0000-0000-000000000004', '20000000-0000-0000-0000-000000000005', N'Black Friday 970x250'),
('30000000-0000-0000-0000-000000000005', '20000000-0000-0000-0000-000000000003', N'Vanocni akce 160x600'),
('30000000-0000-0000-0000-000000000006', '20000000-0000-0000-0000-000000000004', N'Vanocni akce 320x50'),
('30000000-0000-0000-0000-000000000007', '20000000-0000-0000-0000-000000000001', N'Novorocni vyprodej 300x250'),
('30000000-0000-0000-0000-000000000008', '20000000-0000-0000-0000-000000000002', N'Testovaci banner 728x90');

INSERT INTO Campaign (Id, Name) VALUES
('40000000-0000-0000-0000-000000000001', N'Leto 2025'),
('40000000-0000-0000-0000-000000000002', N'Black Friday 2025'),
('40000000-0000-0000-0000-000000000003', N'Vanoce 2025');

INSERT INTO BannerPosition (Id, WebId, ResolutionId, PriceType, PriceAmount) VALUES
('50000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', 'Day',   500.00),
('50000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002', 'Click', 2.50),
('50000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000005', 'Day',   1200.00),
('50000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000001', 'Click', 3.00),
('50000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000003', 'Day',   800.00),
('50000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000002', 'Day',   950.00),
('50000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000004', 'Click', 1.20),
('50000000-0000-0000-0000-000000000008', '10000000-0000-0000-0000-000000000003', '20000000-0000-0000-0000-000000000001', 'Day',   600.00),
('50000000-0000-0000-0000-000000000009', '10000000-0000-0000-0000-000000000004', '20000000-0000-0000-0000-000000000003', 'Click', 4.00),
('50000000-0000-0000-0000-000000000010', '10000000-0000-0000-0000-000000000004', '20000000-0000-0000-0000-000000000005', 'Day',   1500.00);

-- Pozn.: CP1 (...0001) a CP10 (...0010) se prekryvaji na stejne BannerPosition
-- (Seznam 300x250) -> demonstruje mezeru v modelu (chybejici overlap-booking constraint).
INSERT INTO CampaignPlacement (Id, CampaignId, BannerId, BannerPositionId, ValidFrom, ValidTo) VALUES
('60000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000001', '2025-06-01', '2025-06-30'),
('60000000-0000-0000-0000-000000000002', '40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000002', '50000000-0000-0000-0000-000000000006', '2025-06-01', '2025-06-30'),
('60000000-0000-0000-0000-000000000003', '40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000004', '2025-06-15', '2025-07-15'),
('60000000-0000-0000-0000-000000000004', '40000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000003', '50000000-0000-0000-0000-000000000008', '2025-11-20', '2025-11-30'),
('60000000-0000-0000-0000-000000000005', '40000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000004', '50000000-0000-0000-0000-000000000003', '2025-11-20', '2025-11-30'),
('60000000-0000-0000-0000-000000000006', '40000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000004', '50000000-0000-0000-0000-000000000010', '2025-11-25', '2025-12-02'),
('60000000-0000-0000-0000-000000000007', '40000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000005', '50000000-0000-0000-0000-000000000005', '2025-12-01', '2025-12-24'),
('60000000-0000-0000-0000-000000000008', '40000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000005', '50000000-0000-0000-0000-000000000009', '2025-12-01', '2025-12-24'),
('60000000-0000-0000-0000-000000000009', '40000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000006', '50000000-0000-0000-0000-000000000007', '2025-12-10', '2025-12-31'),
('60000000-0000-0000-0000-000000000010', '40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000007', '50000000-0000-0000-0000-000000000001', '2025-07-01', '2025-07-10'),
('60000000-0000-0000-0000-000000000011', '40000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000008', '50000000-0000-0000-0000-000000000002', '2025-11-20', '2025-11-30'),
('60000000-0000-0000-0000-000000000012', '40000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000007', '50000000-0000-0000-0000-000000000004', '2025-12-15', '2025-12-31');

-- Kliky, co konvertuji na objednavku, maji pevny literal (70000000-...-0001/02/04/05/07),
-- ostatni pouzivaji NEWID(), protoze na ne nic dalsi neodkazuje.
INSERT INTO Click (Id, CampaignPlacementId, ClickedAt) VALUES
('70000000-0000-0000-0000-000000000001', '60000000-0000-0000-0000-000000000001', '2025-06-05T10:15:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000001', '2025-06-10T14:02:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000001', '2025-06-20T09:47:00'),
('70000000-0000-0000-0000-000000000002', '60000000-0000-0000-0000-000000000002', '2025-06-03T08:30:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000002', '2025-06-15T16:20:00'),
('70000000-0000-0000-0000-000000000004', '60000000-0000-0000-0000-000000000004', '2025-11-21T11:05:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000004', '2025-11-22T13:40:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000004', '2025-11-23T19:12:00'),
('70000000-0000-0000-0000-000000000005', '60000000-0000-0000-0000-000000000005', '2025-11-24T20:00:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000005', '2025-11-25T21:33:00'),
('70000000-0000-0000-0000-000000000007', '60000000-0000-0000-0000-000000000007', '2025-12-05T12:10:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000007', '2025-12-12T17:55:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000007', '2025-12-20T22:04:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000009', '2025-12-15T15:18:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000011', '2025-11-26T10:44:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000011', '2025-11-27T18:29:00'),
(NEWID(),                                 '60000000-0000-0000-0000-000000000011', '2025-11-28T09:03:00');

-- Cust9 (...0009) a Cust10 (...0010) zamerne nemaji objednavku -> testuje zakaznika bez orderu
INSERT INTO Customer (Id, FirstName, LastName, Email) VALUES
('80000000-0000-0000-0000-000000000001', N'Jana',     N'Novakova',  N'jana.novakova@example.cz'),
('80000000-0000-0000-0000-000000000002', N'Petr',     N'Svoboda',   N'petr.svoboda@example.cz'),
('80000000-0000-0000-0000-000000000003', N'Lucie',    N'Dvorakova', N'lucie.dvorakova@example.cz'),
('80000000-0000-0000-0000-000000000004', N'Tomas',    N'Prochazka', N'tomas.prochazka@example.cz'),
('80000000-0000-0000-0000-000000000005', N'Eva',      N'Kucerova',  N'eva.kucerova@example.cz'),
('80000000-0000-0000-0000-000000000006', N'Martin',   N'Vesely',    N'martin.vesely@example.cz'),
('80000000-0000-0000-0000-000000000007', N'Katerina', N'Horakova',  N'katerina.horakova@example.cz'),
('80000000-0000-0000-0000-000000000008', N'Jakub',    N'Nemec',     N'jakub.nemec@example.cz'),
('80000000-0000-0000-0000-000000000009', N'Barbora',  N'Pokorna',   N'barbora.pokorna@example.cz'),
('80000000-0000-0000-0000-000000000010', N'Filip',    N'Marek',     N'filip.marek@example.cz');

-- Order3, Order6, Order8 jsou organicke (ClickId = NULL) -> testuje nullable atribuci
INSERT INTO [Order] (Id, CustomerId, ClickId, OrderDate, Price, Margin) VALUES
(NEWID(), '80000000-0000-0000-0000-000000000001', '70000000-0000-0000-0000-000000000001', '2025-06-05', 1500.00, 300.00),
(NEWID(), '80000000-0000-0000-0000-000000000002', '70000000-0000-0000-0000-000000000002', '2025-06-03',  899.00, 150.00),
(NEWID(), '80000000-0000-0000-0000-000000000003', NULL,                                   '2025-06-10',  250.00,  50.00),
(NEWID(), '80000000-0000-0000-0000-000000000004', '70000000-0000-0000-0000-000000000004', '2025-11-21', 3200.00, 600.00),
(NEWID(), '80000000-0000-0000-0000-000000000005', '70000000-0000-0000-0000-000000000005', '2025-11-24', 4500.00, 900.00),
(NEWID(), '80000000-0000-0000-0000-000000000006', NULL,                                   '2025-11-25',  180.00,  20.00),
(NEWID(), '80000000-0000-0000-0000-000000000007', '70000000-0000-0000-0000-000000000007', '2025-12-05',  670.00, 120.00),
(NEWID(), '80000000-0000-0000-0000-000000000008', NULL,                                   '2025-12-20',   99.00,  15.00);
GO
