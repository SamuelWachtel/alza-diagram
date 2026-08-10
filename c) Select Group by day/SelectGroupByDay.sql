/* =========================================================
   Přiznávám, že tuto úlohu jsem musel řešit s AI
   c) Pro jednotlive dny v tydnu vycisli celkovou bilanci
      (vynos minus naklady) vsech baneru placenych za den (PriceType = 'Day').
      Vysledek ma 7 radku, seraze od pondeli po nedeli.

   Naklady jsou fixni castka za KAZDY aktivni den placementu (ValidFrom..ValidTo),
   takze je potreba rozsah dat rozbalit na jednotlive kalendarni dny
   (rekurzivni CTE DayPlacements) a zjistit, na jaky den v tydnu kazdy pada.

   Vynos je Margin objednavek prisly pres Click z Day-placenych placementu,
   podle dne v tydnu, kdy objednavka vznikla (OrderDate).

   WeekdayNames je pevna "kostra" 7 dnu - LEFT JOIN z ni garantuje presne
   7 radku ve vysledku i pro dny bez zadnych dat (Cost/Revenue = 0 pres COALESCE).
   ========================================================= */

SET DATEFIRST 1; -- 1 = pondeli ... 7 = nedele

WITH DayPlacements AS (
    -- rozbal kazdy Day-placeny CampaignPlacement na jednotlive aktivni dny
    SELECT
        cp.Id AS CampaignPlacementId,
        bp.PriceAmount,
        cp.ValidFrom AS [Date],
        cp.ValidTo
    FROM CampaignPlacement AS cp
    JOIN BannerPosition AS bp ON bp.Id = cp.BannerPositionId
    WHERE bp.PriceType = 'Day'

    UNION ALL

    SELECT
        CampaignPlacementId,
        PriceAmount,
        DATEADD(day, 1, [Date]),
        ValidTo
    FROM DayPlacements
    WHERE DATEADD(day, 1, [Date]) <= ValidTo
),
CostByWeekday AS (
    SELECT
        DATEPART(WEEKDAY, [Date]) AS DayNum,
        SUM(PriceAmount) AS Cost
    FROM DayPlacements
    GROUP BY DATEPART(WEEKDAY, [Date])
),
RevenueByWeekday AS (
    SELECT
        DATEPART(WEEKDAY, o.OrderDate) AS DayNum,
        SUM(o.Margin) AS Revenue
    FROM CampaignPlacement AS cp
    JOIN BannerPosition AS bp ON bp.Id = cp.BannerPositionId
    JOIN Click ON Click.CampaignPlacementId = cp.Id
    JOIN [Order] AS o ON o.ClickId = Click.Id
    WHERE bp.PriceType = 'Day'
    GROUP BY DATEPART(WEEKDAY, o.OrderDate)
),
WeekdayNames AS (
    SELECT 1 AS DayNum, N'Pondeli' AS DayName
    UNION ALL SELECT 2, N'Utery'
    UNION ALL SELECT 3, N'Streda'
    UNION ALL SELECT 4, N'Ctvrtek'
    UNION ALL SELECT 5, N'Patek'
    UNION ALL SELECT 6, N'Sobota'
    UNION ALL SELECT 7, N'Nedele'
)
SELECT
    WeekdayNames.DayName,
    COALESCE(RevenueByWeekday.Revenue, 0) - COALESCE(CostByWeekday.Cost, 0) AS Balance
FROM WeekdayNames
LEFT JOIN CostByWeekday    ON CostByWeekday.DayNum    = WeekdayNames.DayNum
LEFT JOIN RevenueByWeekday ON RevenueByWeekday.DayNum = WeekdayNames.DayNum
ORDER BY WeekdayNames.DayNum
OPTION (MAXRECURSION 366);
