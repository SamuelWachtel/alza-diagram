/* =========================================================
   Constraints jsem navrhl v UML diagramu, Claude pak vygeneroval tento script.
   
   e) Navrh constraintu - podle poznamek v AlzaUML.drawio

   Kazda sekce odkazuje na konkretni {constraint} note z diagramu,
   u ktere entity/pole se nachazi, a proc dany typ constraintu
   (CHECK / UNIQUE / TRIGGER / DENY) - ne jiny - je spravna volba.

   Toto je samostatny referencni prehled; konkretni implementace
   uz jednou bezi v AlzaBannerSystem_CreateAndSeed.sql - tady jde
   o to shrnout VSECHNY constrainty na jednom miste a zduvodnit je.
   ========================================================= */

-- =========================================================
-- 1. PRIMARY KEY
-- =========================================================
-- Implicitni na vsech 9 entitach v diagramu ("PK Id:Guid").
-- Nic dalsiho k reseni - kazda tabulka ma UNIQUEIDENTIFIER PK.

-- =========================================================
-- 2. FOREIGN KEY (+ NOT NULL / nullable)
-- =========================================================
-- Diagram: kazde "FK ...Id:Guid" pole. Vsechny NOT NULL,
-- KROME Order.ClickId - diagram to explicitne oznacuje
-- "FK ClickId:Guid (nullable, unique)", protoze objednavka
-- bez banner atribuce (organicky nakup) je platny stav.
--
--   Banner.ResolutionId            -> Resolution.Id           NOT NULL
--   BannerPosition.WebId           -> Web.Id                  NOT NULL
--   BannerPosition.ResolutionId    -> Resolution.Id            NOT NULL
--   CampaignPlacement.CampaignId   -> Campaign.Id              NOT NULL
--   CampaignPlacement.BannerId     -> Banner.Id                NOT NULL
--   CampaignPlacement.BannerPositionId -> BannerPosition.Id    NOT NULL
--   Click.CampaignPlacementId      -> CampaignPlacement.Id     NOT NULL
--   Order.CustomerId               -> Customer.Id              NOT NULL
--   Order.ClickId                  -> Click.Id                NULL  <-- diagram: "(nullable, unique)"

-- =========================================================
-- 3. UNIQUE
-- =========================================================

-- Diagram: "AK1 Width:int", "AK1 Height:int" na Resolution - composite AK.
-- Proc UNIQUE, ne jen CHECK: brani duplicitnim radkum se stejnym rozlisenim
-- (300x250 zapsane vickrat pod jinym Id).
ALTER TABLE Resolution
ADD CONSTRAINT UQ_Resolution_WidthHeight UNIQUE (Width, Height);

-- Diagram nezminuje explicitne, ale plyne z Customer jako identity
-- zakaznika - bez tohoto by sel zalozit dvojnik se stejnym emailem.
ALTER TABLE Customer
ADD CONSTRAINT UQ_Customer_Email UNIQUE (Email);

-- Diagram: "FK ClickId:Guid (nullable, unique)" na Order.
-- Proc FILTERED unique index, ne obycejny UNIQUE constraint:
-- SQL Server (na rozdil od Postgresu/Oraclu) povoli v UNIQUE
-- constraintu jen JEDNU NULL hodnotu, ne libovolny pocet - a Order
-- muze mit vic organickych objednavek (ClickId = NULL) najednou.
CREATE UNIQUE INDEX UQ_Order_ClickId
ON [Order](ClickId)
WHERE ClickId IS NOT NULL;

-- =========================================================
-- 4. CHECK
-- =========================================================

-- Diagram (Resolution note): "CHECK: Width > 0, Height > 0"
ALTER TABLE Resolution
ADD CONSTRAINT CK_Resolution_Width_Positive  CHECK (Width  > 0),
    CONSTRAINT CK_Resolution_Height_Positive CHECK (Height > 0);

-- Diagram (Web note): "CHECK LEN(Name) > 0"
ALTER TABLE Web
ADD CONSTRAINT CK_Web_Name_NotEmpty CHECK (LEN(Name) > 0);

-- Diagram (Banner note): "CHECK LEN(Name) > 0"
ALTER TABLE Banner
ADD CONSTRAINT CK_Banner_Name_NotEmpty CHECK (LEN(Name) > 0);

-- Diagram (Campaign note): "CHECK LEN(Name) > 0"
ALTER TABLE Campaign
ADD CONSTRAINT CK_Campaign_Name_NotEmpty CHECK (LEN(Name) > 0);

-- Diagram (BannerPosition note): "CHECK PriceAmount > 0, PriceType IN ('Day','Click')"
ALTER TABLE BannerPosition
ADD CONSTRAINT CK_BannerPosition_PriceType           CHECK (PriceType IN ('Day', 'Click')),
    CONSTRAINT CK_BannerPosition_PriceAmount_Positive CHECK (PriceAmount > 0);

-- Diagram (CampaignPlacement note): "CHECK ValidFrom < ValidTo"
ALTER TABLE CampaignPlacement
ADD CONSTRAINT CK_CampaignPlacement_ValidPeriod CHECK (ValidFrom < ValidTo);

-- Diagram (Customer note): "CHECK LEN(FirstName)>0, LEN(LastName)>0, LEN(Email)>0,
-- REGEXP_LIKE(Email, '^[^@\s]+@[^@\s]+\.[^@\s]+$')"
-- REGEXP_LIKE je dostupne az od SQL Server 2025 / Azure SQL - pokud cilis
-- na starsi verzi, nahradi ho LIKE '%_@_%._%' (slabsi, ale funkcni na vsem).
ALTER TABLE Customer
ADD CONSTRAINT CK_Customer_FirstName_NotEmpty CHECK (LEN(FirstName) > 0),
    CONSTRAINT CK_Customer_LastName_NotEmpty  CHECK (LEN(LastName)  > 0),
    CONSTRAINT CK_Customer_Email_NotEmpty     CHECK (LEN(Email)     > 0);
-- ALTER TABLE Customer ADD CONSTRAINT CK_Customer_Email_Format
--     CHECK (REGEXP_LIKE(Email, '^[^@\s]+@[^@\s]+\.[^@\s]+$'));   -- SQL Server 2025+ / Azure SQL

-- Diagram (Order note): "CHECK Price > 0, Margin < Price"
ALTER TABLE [Order]
ADD CONSTRAINT CK_Order_Price_Positive       CHECK (Price > 0),
    CONSTRAINT CK_Order_Margin_LessThanPrice CHECK (Margin < Price);

-- =========================================================
-- 5. TRIGGER
-- =========================================================

-- Diagram (CampaignPlacement note, napojena na BannerPosition.ResolutionId
-- i Banner.ResolutionId): "TRIGGER BannerPosition.ResolutionId == Banner.ResolutionId,
-- AFTER INSERT, UPDATE ON CampaignPlacement"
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

-- Diagram (Banner note): "TRIGGER AFTER UPDATE ON Banner" - mirror predchoziho
-- pravidla z opacne strany: bez tohoto by UPDATE Banner.ResolutionId mohl
-- tise rozbit uz existujici CampaignPlacement, aniz by se prvni trigger vubec spustil.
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

-- Diagram (BannerPosition note): "TRIGGER AFTER UPDATE ON BannerPosition" - symetricky
-- mirror pro opacny smer (zmena BannerPosition.ResolutionId).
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

-- =========================================================
-- 6. DENY (permission-based constraint, ne CHECK ani trigger)
-- =========================================================

-- Diagram (Resolution note): "DENY UPDATE" (spolu s CHECK Width/Height > 0 vyse).
-- Proc DENY, ne dalsi trigger: Resolution je referencni/lookup tabulka
-- (kanonicke velikosti banneru - "300x250" apod.), ktera by se nemela
-- editovat, jen rozsirovat novymi radky. DENY na urovni opravneni je
-- odolnejsi nez trigger - nejde tise vypnout (DISABLE TRIGGER) a nezavisi
-- na tom, jestli nekdo pozdeji trigger zapomene/zrusi.
-- <AppRole> nahrad skutecnou rolí, pod kterou bezi aplikace.
DENY UPDATE ON Resolution(Width, Height) TO AppRole;
