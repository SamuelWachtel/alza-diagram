/* =========================================================
   Přiznávám, že tuto úlohu jsem musel řešit s AI
   b) Vypis vsech kampani a jejich bilance (vynos minus naklady),
      serazene od nejvyhodnejsi po nejmene vyhodnou.

   Vynos  = SUM(Order.Margin) pres CampaignPlacement -> Click -> Order
   Naklady = cena za banner. pozici podle PriceType:
             'Day'   -> PriceAmount * pocet dni (ValidFrom..ValidTo)
             'Click' -> PriceAmount * pocet kliku na tom placementu

   Pouzity JOINy na odvozene tabulky (subquery v FROM/JOIN) namisto CTE,
   aby se Revenue a Cost agregovaly na uroven kampane PRED spojenim
   s Campaign - jinak by fan-out (vic Clicku/Orderu na jeden placement)
   znasobil "Day" naklady, ktere jsou fixni za cely placement.
   ========================================================= */

SELECT
    Campaign.Id,
    Campaign.Name,
    COALESCE(Revenue.Revenue, 0) - COALESCE(Cost.Cost, 0) AS Balance
FROM Campaign
LEFT JOIN (
    SELECT
        cp.CampaignId,
        SUM(o.Margin) AS Revenue
    FROM CampaignPlacement AS cp
    JOIN Click ON Click.CampaignPlacementId = cp.Id
    JOIN [Order] AS o ON o.ClickId = Click.Id
    GROUP BY cp.CampaignId
) AS Revenue ON Revenue.CampaignId = Campaign.Id
LEFT JOIN (
    SELECT
        cp.CampaignId,
        SUM(
            CASE bp.PriceType
                WHEN 'Day'   THEN bp.PriceAmount * DATEDIFF(day, cp.ValidFrom, cp.ValidTo)
                WHEN 'Click' THEN bp.PriceAmount * COALESCE(cc.ClickCount, 0)
            END
        ) AS Cost
    FROM CampaignPlacement AS cp
    JOIN BannerPosition AS bp ON bp.Id = cp.BannerPositionId
    LEFT JOIN (
        SELECT CampaignPlacementId, COUNT(*) AS ClickCount
        FROM Click
        GROUP BY CampaignPlacementId
    ) AS cc ON cc.CampaignPlacementId = cp.Id
    GROUP BY cp.CampaignId
) AS Cost ON Cost.CampaignId = Campaign.Id
ORDER BY Balance DESC;
