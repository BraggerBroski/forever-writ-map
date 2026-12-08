# Forever Writ Map

An interactive map of WoW Forever Craftsman's Writ turn-ins: filter by profession and tier, click a zone or pin for the NPC, coordinates and items, and see live writ and item costs by region, ruleset and faction.

- Writ and turn-in data: Wowhead's Craftsman's Writs guide and its comments, plus wow4ever.quest coordinates.
- Live auction prices: [Data by Umbral Market](https://umbralmarket.com/forever) (refreshes hourly while open). TradeSkillMaster price files can be loaded as a backup.

## WritMap addon (WoW Forever)

The `addon/WritMap` folder is an in-game version (`/writ`):

- **Writs tab:** every writ with its hand-in NPC, filters by profession and tier, and writ + item cost (and cost per 100 rep) from TradeSkillMaster, Auctionator or your own auction house searches. Click a row for a waypoint.
- **Shopping tab:** tick writs (or "Pick 10 cheapest per rep") to build a list of writ scrolls and crafted items still missing from your bags. At the auction house, click Search, then Buy: it finds the cheapest listing and buys one per click (the game requires a click for each purchase). Listings priced over 2x the usual TSM/Auctionator price need a shift-click.
- **Route tab:** builds the shortest turn-in route from the writs in your bags and quest log, starting where you stand, and sets waypoints one stop at a time (TomTom arrows if installed).

Install: copy the `WritMap` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
