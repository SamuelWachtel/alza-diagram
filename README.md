# Alza Banner System

Diagram jsem navrhl v drawio jako UML, následně nechal Claude podle něj vygenerovat ER Diagram. Přiznávám, že Claude objevil chybu, kdy jsem kompletně vypustil tabulku Click v mé původní verzi. 
Podle UML jsem přes Claude nechal vypracovat `AlzaBannerSystem_CreateAndSeed.sql` a v DBeaver pak podle této db testoval query pro úlohy b) a c)

## Struktura

| Soubor / složka | Obsah |
|---|---|
| `AlzaBannerSystem_CreateAndSeed.sql` | Vytvoří databázi `AlzaBannerSystem` (tabulky, constrainty, triggery, indexy) a naplní ji testovacími daty (77 řádků). |
| `a) Diagram/` | UML/ERD diagram — `AlzaUML.drawio` (zdroj), `AlzaUML.png` (obrázek), `ERD_AlzaUML.mmd` (Mermaid). |
| `b) Select all Campaigns/` | Výpis všech kampaní s bilancí (výnos − náklady), od nejvýhodnější. |
| `c) Select Group by day/` | Bilance bannerů placených za den, seskupená podle dnů v týdnu (7 řádků, Po–Ne). |
| `d) Indexes/` | Návrh indexů a zdůvodnění. |
| `e) Constraints/` | Přehled všech constraintů (PK, FK, UNIQUE, CHECK, TRIGGER, DENY) a proč je zvolen daný typ. |