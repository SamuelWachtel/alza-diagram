# Indexy

## FK sloupce

SQL Server u FK sloupce automaticky žádný index nevytvoří — bez indexu je každý JOIN od "mnoho" strany k "jedna" straně table scan.

| Sloupec | Proč |
|---|---|
| `Banner.ResolutionId` | JOIN na `Resolution` |
| `BannerPosition.WebId` | JOIN na `Web` |
| `BannerPosition.ResolutionId` | JOIN na `Resolution` |
| `CampaignPlacement.CampaignId` | JOIN na `Campaign` |
| `CampaignPlacement.BannerId` | JOIN na `Banner` |
| `CampaignPlacement.BannerPositionId` | JOIN na `BannerPosition` |
| `Click.CampaignPlacementId` | JOIN na `CampaignPlacement` — `Click` je tabulka s nejvyšším očekávaným objemem záznamů (každý proklik = řádek) |
| `Order.CustomerId` | JOIN na `Customer` |

## Composite indexy podle konkrétních dotazů

| Index | Proč |
|---|---|
| `Click(CampaignPlacementId, ClickedAt)` | fakturace "za proklik" za období — filtr na oba sloupce najednou |
| `Order(CustomerId, OrderDate)` | historie objednávek jednoho zákazníka řazená podle data |
| `CampaignPlacement(BannerPositionId, ValidFrom, ValidTo)` | byznys check "je tahle pozice volná v tomto termínu, než do ní zaplánuju nový banner?" |

## Filtrované indexy

`PriceType` má jen 2 hodnoty (`Day`/`Click`), takže obyčejný index na něj samotný by měl nízkou selektivitu. Fakturační joby se navíc vždy ptají na jeden typ najednou.

| Index | Proč |
|---|---|
| `BannerPosition(Id) INCLUDE (PriceAmount) WHERE PriceType = 'Day'` | denní fakturace — malý a rychlý index bez ohledu na růst tabulky |
| `BannerPosition(Id) INCLUDE (PriceAmount) WHERE PriceType = 'Click'` | click fakturace, symetricky |
| `Order(ClickId) WHERE ClickId IS NOT NULL` (unique) | "1 klik = nejvýš 1 objednávka" + JOIN na `Click`; filtrovaný, protože SQL Server povolí v obyčejném UNIQUE jen jednu NULL hodnotu, ne libovolný počet, a organických objednávek (`ClickId = NULL`) může být víc |

## Time-series indexy přes celou tabulku

Composite indexy výše mají vždy jiný sloupec na první pozici, takže nepomůžou dotazu, který filtruje čistě podle data/času bez ohledu na kampaň nebo zákazníka.

| Index | Proč |
|---|---|
| `Order(OrderDate)` | denní/týdenní reporting ("kolik jsme prodali včera") přes všechny zákazníky |
| `Click(ClickedAt)` | celková návštěvnost/prokliky v čase přes všechny pozice |

## Unique (dedup, ne performance)

| Index | Proč |
|---|---|
| `Resolution(Width, Height)` | zabrání duplicitním řádkům se stejným rozlišením |
| `Customer(Email)` | zabrání dvojníkovi se stejným emailem |

## Fyzický design

`Click` a `Order` jsou tabulky s očekávaným velkým objemem záznamů. Obě mají GUID (`NEWID()`) jako clustered PK — náhodné GUID při každém insertu fragmentuje B-strom (page splits po celé stránce), což s růstem tabulky zhoršuje insert i read výkon. Doporučení: `NEWSEQUENTIALID()` jako DEFAULT na těchto dvou tabulkách, nebo sekvenční GUID generovaný v .NET (např. `Guid.CreateVersion7()`), místo náhodného `Guid.NewGuid()`.
