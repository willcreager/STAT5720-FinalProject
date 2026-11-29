SELECT *
  FROM [STAT5720-FinalProject].[dbo].[mlb_player_season_modeling]
  WHERE ((PA >= 150 OR [IP] >= 40) OR (Season = 2020 AND (PA >= 50 OR [IP] >= 15)))