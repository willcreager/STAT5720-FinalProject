USE [STAT5720-FinalProject];
GO

DROP TABLE IF EXISTS dbo.mlb_player_season_modeling;
GO

WITH 
-- 1. Aggregate Batting strictly by the true League of each team_id stint
Bat_Agg AS (
    SELECT 
        b.Season,
        CASE WHEN st.league_id = 103 THEN 'AL' WHEN st.league_id = 104 THEN 'NL' END AS League,
        b.mlb_id,
        MAX(b.player_name) AS player_name,
        MAX(b.position) AS primary_pos,
        SUM(CAST(b.gamesPlayed AS INT)) AS bat_G,
        SUM(CAST(b.plateAppearances AS INT)) AS PA,
        SUM(CAST(b.atBats AS INT)) AS AB,
        SUM(CAST(b.runs AS INT)) AS R,
        SUM(CAST(b.hits AS INT)) AS H,
        SUM(CAST(b.doubles AS INT)) AS [2B],
        SUM(CAST(b.triples AS INT)) AS [3B],
        SUM(CAST(b.homeRuns AS INT)) AS HR,
        SUM(CAST(b.rbi AS INT)) AS RBI,
        SUM(CAST(b.stolenBases AS INT)) AS SB,
        SUM(CAST(b.baseOnBalls AS INT)) AS BB,
        SUM(CAST(b.strikeOuts AS INT)) AS SO,
        CAST(SUM(CAST(b.hits AS FLOAT)) / NULLIF(SUM(CAST(b.atBats AS FLOAT)), 0) AS DECIMAL(5,3)) AS AVG,
        CAST((SUM(CAST(b.hits AS FLOAT)) + SUM(CAST(b.baseOnBalls AS FLOAT)) + SUM(CAST(b.hitByPitch AS FLOAT))) / 
             NULLIF(SUM(CAST(b.atBats AS FLOAT)) + SUM(CAST(b.baseOnBalls AS FLOAT)) + SUM(CAST(b.hitByPitch AS FLOAT)) + SUM(CAST(b.sacFlies AS FLOAT)), 0) AS DECIMAL(5,3)) AS OBP,
        CAST(SUM(CAST(b.totalBases AS FLOAT)) / NULLIF(SUM(CAST(b.atBats AS FLOAT)), 0) AS DECIMAL(5,3)) AS SLG
    FROM dbo.mlb_batting_season b
    INNER JOIN dbo.mlb_standings_season st
        ON b.Season = st.Season 
       AND CAST(b.team_id AS INT) = CAST(st.team_id AS INT)
    GROUP BY b.Season, CASE WHEN st.league_id = 103 THEN 'AL' WHEN st.league_id = 104 THEN 'NL' END, b.mlb_id
),

-- 2. Aggregate Pitching strictly by the true League of each team_id stint
Pit_Agg AS (
    SELECT 
        p.Season,
        CASE WHEN st.league_id = 103 THEN 'AL' WHEN st.league_id = 104 THEN 'NL' END AS League,
        p.mlb_id,
        MAX(p.player_name) AS player_name,
        SUM(CAST(p.gamesPlayed AS INT)) AS pit_G,
        SUM(CAST(p.gamesStarted AS INT)) AS GS,
        SUM(CAST(p.wins AS INT)) AS W,
        SUM(CAST(p.losses AS INT)) AS L,
        SUM(CAST(p.saves AS INT)) AS SV,
        SUM(CAST(p.holds AS INT)) AS HLD,
        SUM(CAST(p.earnedRuns AS INT)) AS ER,
        SUM(CAST(p.hits AS INT)) AS pit_H,
        SUM(CAST(p.homeRuns AS INT)) AS pit_HR,
        SUM(CAST(p.baseOnBalls AS INT)) AS pit_BB,
        SUM(CAST(p.strikeOuts AS INT)) AS pit_SO,
        SUM(FLOOR(CAST(p.inningsPitched AS FLOAT)) * 3 + ROUND((CAST(p.inningsPitched AS FLOAT) - FLOOR(CAST(p.inningsPitched AS FLOAT))) * 10, 0)) / 3.0 AS IP_true,
        CAST((SUM(CAST(p.earnedRuns AS FLOAT)) * 9.0) / 
             NULLIF(SUM(FLOOR(CAST(p.inningsPitched AS FLOAT)) * 3 + ROUND((CAST(p.inningsPitched AS FLOAT) - FLOOR(CAST(p.inningsPitched AS FLOAT))) * 10, 0)) / 3.0, 0) AS DECIMAL(5,2)) AS ERA,
        CAST((SUM(CAST(p.baseOnBalls AS FLOAT) + CAST(p.hits AS FLOAT))) / 
             NULLIF(SUM(FLOOR(CAST(p.inningsPitched AS FLOAT)) * 3 + ROUND((CAST(p.inningsPitched AS FLOAT) - FLOOR(CAST(p.inningsPitched AS FLOAT))) * 10, 0)) / 3.0, 0) AS DECIMAL(5,2)) AS WHIP
    FROM dbo.mlb_pitching_season p
    INNER JOIN dbo.mlb_standings_season st
        ON p.Season = st.Season 
       AND CAST(p.team_id AS INT) = CAST(st.team_id AS INT)
    GROUP BY p.Season, CASE WHEN st.league_id = 103 THEN 'AL' WHEN st.league_id = 104 THEN 'NL' END, p.mlb_id
),

-- 3. Primary Team per (Season, League, mlb_id) using standings-verified League
All_Team_Appearances AS (
    SELECT b.Season, CASE WHEN st.league_id = 103 THEN 'AL' WHEN st.league_id = 104 THEN 'NL' END AS League, b.mlb_id, CAST(b.team_id AS INT) AS team_id, CAST(b.gamesPlayed AS INT) AS G
    FROM dbo.mlb_batting_season b
    INNER JOIN dbo.mlb_standings_season st ON b.Season = st.Season AND CAST(b.team_id AS INT) = CAST(st.team_id AS INT)
    UNION ALL
    SELECT p.Season, CASE WHEN st.league_id = 103 THEN 'AL' WHEN st.league_id = 104 THEN 'NL' END AS League, p.mlb_id, CAST(p.team_id AS INT) AS team_id, CAST(p.gamesPlayed AS INT) AS G
    FROM dbo.mlb_pitching_season p
    INNER JOIN dbo.mlb_standings_season st ON p.Season = st.Season AND CAST(p.team_id AS INT) = CAST(st.team_id AS INT)
),

Primary_Team AS (
    SELECT 
        Season, League, mlb_id, team_id,
        ROW_NUMBER() OVER (PARTITION BY Season, League, mlb_id ORDER BY SUM(G) DESC) AS rn
    FROM All_Team_Appearances
    GROUP BY Season, League, mlb_id, team_id
),

-- 4. Pivot MVP, Cy Young, and Rookie of the Year Shares per (Season, League, mlb_id)
Awards_Pivot AS (
    SELECT 
        yearID AS Season,
        TRIM(lgID) AS League,
        CAST(mlb_id AS BIGINT) AS mlb_id,
        MAX(CASE WHEN awardID = 'Most Valuable Player' THEN pointsWon ELSE 0 END) AS mvp_pointsWon,
        MAX(CASE WHEN awardID = 'Most Valuable Player' THEN votesFirst ELSE 0 END) AS mvp_votesFirst,
        MAX(CASE WHEN awardID = 'Most Valuable Player' THEN vote_share ELSE 0.0 END) AS mvp_vote_share,
        MAX(CASE WHEN awardID = 'Cy Young Award' THEN pointsWon ELSE 0 END) AS cy_pointsWon,
        MAX(CASE WHEN awardID = 'Cy Young Award' THEN votesFirst ELSE 0 END) AS cy_votesFirst,
        MAX(CASE WHEN awardID = 'Cy Young Award' THEN vote_share ELSE 0.0 END) AS cy_vote_share,
        MAX(CASE WHEN awardID = 'Rookie of the Year' THEN pointsWon ELSE 0 END) AS roy_pointsWon,
        MAX(CASE WHEN awardID = 'Rookie of the Year' THEN votesFirst ELSE 0 END) AS roy_votesFirst,
        MAX(CASE WHEN awardID = 'Rookie of the Year' THEN vote_share ELSE 0.0 END) AS roy_vote_share
    FROM dbo.lahman_awards_shares
    WHERE awardID IN ('Most Valuable Player', 'Cy Young Award', 'Rookie of the Year')
      AND mlb_id IS NOT NULL
    GROUP BY yearID, TRIM(lgID), CAST(mlb_id AS BIGINT)
)

-- 5. Final Join into Materialized Modeling Table
SELECT 
    COALESCE(b.Season, p.Season) AS Season,
    COALESCE(b.League, p.League) AS League,
    COALESCE(b.mlb_id, p.mlb_id) AS mlb_id,
    COALESCE(b.player_name, p.player_name) AS player_name,
    COALESCE(b.primary_pos, 'P') AS primary_pos,
    
    -- Primary Team & Standings Context
    st.team_name,
    CAST(st.wins AS INT) AS team_wins,
    CAST(st.losses AS INT) AS team_losses,
    CAST(st.win_pct AS DECIMAL(4,3)) AS team_win_pct,
    CAST(st.division_rank AS INT) AS team_div_rank,
    CAST(st.league_rank AS INT) AS team_lg_rank,

    -- Key Batting Stats (0-filled for pure pitchers)
    COALESCE(b.bat_G, 0) AS bat_G,
    COALESCE(b.PA, 0) AS PA,
    COALESCE(b.AB, 0) AS AB,
    COALESCE(b.R, 0) AS R,
    COALESCE(b.H, 0) AS H,
    COALESCE(b.[2B], 0) AS [2B],
    COALESCE(b.[3B], 0) AS [3B],
    COALESCE(b.HR, 0) AS HR,
    COALESCE(b.RBI, 0) AS RBI,
    COALESCE(b.SB, 0) AS SB,
    COALESCE(b.BB, 0) AS BB,
    COALESCE(b.SO, 0) AS SO,
    b.AVG,
    b.OBP,
    b.SLG,
    CAST(COALESCE(b.OBP, 0) + COALESCE(b.SLG, 0) AS DECIMAL(5,3)) AS OPS,

    -- Key Pitching Stats (0-filled for pure position players)
    COALESCE(p.pit_G, 0) AS pit_G,
    COALESCE(p.GS, 0) AS GS,
    COALESCE(p.W, 0) AS W,
    COALESCE(p.L, 0) AS L,
    COALESCE(p.SV, 0) AS SV,
    COALESCE(p.HLD, 0) AS HLD,
    CAST(COALESCE(p.IP_true, 0) AS DECIMAL(6,2)) AS IP,
    COALESCE(p.ER, 0) AS ER,
    COALESCE(p.pit_H, 0) AS pit_H,
    COALESCE(p.pit_HR, 0) AS pit_HR,
    COALESCE(p.pit_BB, 0) AS pit_BB,
    COALESCE(p.pit_SO, 0) AS pit_SO,
    p.ERA,
    p.WHIP,

    -- MVP, Cy Young, and Rookie of the Year Targets (0-filled if player received 0 votes)
    COALESCE(aw.mvp_pointsWon, 0) AS mvp_pointsWon,
    COALESCE(aw.mvp_votesFirst, 0) AS mvp_votesFirst,
    CAST(COALESCE(aw.mvp_vote_share, 0.0) AS DECIMAL(6,4)) AS mvp_vote_share,
    CASE WHEN COALESCE(aw.mvp_vote_share, 0) > 0 
          AND aw.mvp_vote_share = MAX(aw.mvp_vote_share) OVER (PARTITION BY COALESCE(b.Season, p.Season), COALESCE(b.League, p.League)) 
         THEN 1 ELSE 0 END AS is_mvp_winner,

    COALESCE(aw.cy_pointsWon, 0) AS cy_pointsWon,
    COALESCE(aw.cy_votesFirst, 0) AS cy_votesFirst,
    CAST(COALESCE(aw.cy_vote_share, 0.0) AS DECIMAL(6,4)) AS cy_vote_share,
    CASE WHEN COALESCE(aw.cy_vote_share, 0) > 0 
          AND aw.cy_vote_share = MAX(aw.cy_vote_share) OVER (PARTITION BY COALESCE(b.Season, p.Season), COALESCE(b.League, p.League)) 
         THEN 1 ELSE 0 END AS is_cy_winner,

    COALESCE(aw.roy_pointsWon, 0) AS roy_pointsWon,
    COALESCE(aw.roy_votesFirst, 0) AS roy_votesFirst,
    CAST(COALESCE(aw.roy_vote_share, 0.0) AS DECIMAL(6,4)) AS roy_vote_share,
    CASE WHEN COALESCE(aw.roy_vote_share, 0) > 0 
          AND aw.roy_vote_share = MAX(aw.roy_vote_share) OVER (PARTITION BY COALESCE(b.Season, p.Season), COALESCE(b.League, p.League)) 
         THEN 1 ELSE 0 END AS is_roy_winner

INTO dbo.mlb_player_season_modeling
FROM Bat_Agg b
FULL OUTER JOIN Pit_Agg p
    ON b.Season = p.Season 
   AND b.League = p.League 
   AND b.mlb_id = p.mlb_id
LEFT JOIN Primary_Team pt
    ON COALESCE(b.Season, p.Season) = pt.Season
   AND COALESCE(b.League, p.League) = pt.League
   AND COALESCE(b.mlb_id, p.mlb_id) = pt.mlb_id
   AND pt.rn = 1
LEFT JOIN dbo.mlb_standings_season st
    ON pt.Season = st.Season
   AND pt.team_id = st.team_id
LEFT JOIN Awards_Pivot aw
    ON COALESCE(b.Season, p.Season) = aw.Season
   AND COALESCE(b.League, p.League) = aw.League
   AND COALESCE(b.mlb_id, p.mlb_id) = aw.mlb_id;
GO

-- Quick Verification Check
SELECT TOP 20 Season, League, player_name, team_name, HR, RBI, OPS, W, ERA, IP, mvp_vote_share, cy_vote_share
FROM dbo.mlb_player_season_modeling
WHERE mvp_vote_share > 0 OR cy_vote_share > 0
ORDER BY Season DESC, mvp_vote_share DESC, cy_vote_share DESC;
