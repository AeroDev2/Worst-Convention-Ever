-- v1.1.21 | Temporary Creator Store playlist, selected at the developer's request.
-- Roblox-hosted APMOfficial audio IDs only; no audio files are included.
-- Duration = Creator Store displayed length + one second of rounding margin.
-- The non-looping client stops naturally at the actual audio end.
local catalog={
    {Name="Paparazzi (a)",Id="9042125220",Duration=75},
    {Name="Time To Relax",Id="9044702906",Duration=79},
    {Name="Fashion Lobby",Id="9044539308",Duration=201},
    {Name="Get Funked Up",Id="1843011547",Duration=115},
    {Name="Coin Bonus (a)",Id="1837768444",Duration=130},
    {Name="Curiosity Shop a",Id="1839918406",Duration=155},
    {Name="Ritmo Bossa Nova",Id="1845870546",Duration=103},
    {Name="Shiny Life A",Id="9046274992",Duration=101},
}
-- Preserve the earlier developer-selected tracks for later use, but do not
-- play them while using the temporary Creator Store soundtrack.
catalog.PreviousTitles={
    "Button Room Song","Wub Wub","Tip Toe","Bossin Noba",
    "Long Way To The Top","The Gumball Machine","Get A Snack","Elevating I Think",
}
return catalog
