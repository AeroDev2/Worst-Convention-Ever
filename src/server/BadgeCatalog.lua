-- Worst Convention Ever | edit all Roblox badge IDs here | v0.10.0
-- Create each desired badge in the experience's Creator Dashboard.
-- Replace Id=0 with its real numeric badge ID. Zero intentionally skips awards.
-- Keep definition keys stable; badge IDs must be unique within this table.
return {
    EnableRobloxAwards=false, -- enable after configuring real IDs in the correct experience
    AwardInterval=2, RetrySeconds=60, -- one API award attempt at a time per server
    Early={
        Enabled=false, -- IMPORTANT: turn on immediately BEFORE public launch, not during dev/testing.
        StoreName="WorstConventionEver_LaunchRoster_v1", -- never reset or reuse for private tests
        Key="FirstUniquePlayers",
        FirstLimit=100,
        TotalLimit=1000, -- default: ranks 1–100, then 101–1000. Set 1100 BEFORE launch if desired.
        -- Optional future reward items: existing Config.Items IDs with EarlyReward=true.
        -- Rank is authoritative even if its Roblox badge is disabled/unconfigured.
        Rewards={
            First100={
                -- {Item="founder_pin",Count=1},
            },
            Next1000={
                -- {Item="early_convention_souvenir",Count=1},
            },
        },
    },
    Definitions={
        first100={Id=0,Name="The Original 100",Description="Thank you for being among our first 100 registered players.",Kind="Early",Tier="First100"},
        first1000={Id=0,Name="The Founding Crowd",Description="Thank you for being part of our original convention crowd.",Kind="Early",Tier="Next1000"},
        welcome={Id=0,Name="You Actually Came",Description="Enter the convention for the first time.",Event="Join",Goal=1},
        floor_cash={Id=0,Name="Floor-Based Economy",Description="Find your first piece of mystery floor money.",Event="FloorCash",Goal=1},
        floor_cash10={Id=0,Name="Professional Floor Inspector",Description="Collect floor money ten times.",Event="FloorCash",Goal=10},
        hotel={Id=0,Name="Somewhere to Regret It",Description="Purchase your permanent hotel entitlement.",Kind="Hotel"},
        decorator={Id=0,Name="Interior Design Incident",Description="Place your first hotel decoration.",Kind="Decoration"},
        wardrobe={Id=0,Name="A Questionable Look",Description="Customize your avatar at a hotel mirror.",Kind="Wardrobe"},
        permit={Id=0,Name="Legally Questionable",Description="Earn an approved business permit.",Kind="Permit"},
        npc_sale={Id=0,Name="My First Victim, I Mean Customer",Description="Sell an item to a merchandise NPC.",Event="NPCSale",Goal=1},
        panel={Id=0,Name="Surprisingly Competent",Description="Host a successful panel.",Event="PanelSuccess",Goal=1},
        panel_failure={Id=0,Name="Critical Reception",Description="Fail a hosted panel.",Event="PanelFailure",Goal=1},
        worker={Id=0,Name="Gainfully Employed",Description="Successfully serve your first food or coffee order.",Event="JobOrder",Goal=1},
        worker25={Id=0,Name="Employee of the Convention",Description="Successfully serve 25 food or coffee orders.",Event="JobOrder",Goal=25},
        fire={Id=0,Name="Unpaid Fire Department",Description="Extinguish your first unexplained fire.",Event="FireOut",Goal=1},
        exchange={Id=0,Name="Capitalism Happens",Description="Complete a player trade or dealer-stand checkout.",Event="Trade",Goal=1},
        vending={Id=0,Name="Snack Procurement",Description="Buy a product from a vending machine.",Event="VendingPurchase",Goal=1},
        claw={Id=0,Name="An Actual Claw Professional",Description="Successfully acquire a claw machine prize.",Event="ClawWin",Goal=1},
        entrepreneur={Id=0,Name="Machine Mogul",Description="Purchase your first vending or claw machine.",Kind="Machine"},
        passive_sale={Id=0,Name="It Practically Runs Itself",Description="Make your first sale from an owned machine.",Kind="MachineSales",Goal=1},
        passive_sale25={Id=0,Name="The Machines Are Taking Over",Description="Make 25 sales from owned machines.",Kind="MachineSales",Goal=25},
        attendance7={Id=0,Name="Questionable Dedication",Description="Qualify for attendance on seven separate days.",Kind="Attendance",Goal=7},
        attendance100={Id=0,Name="Practically a Resident",Description="Qualify for attendance on one hundred separate days.",Kind="Attendance",Goal=100},
        wallet={Id=0,Name="Questionably Wealthy",Description="Reach a wallet balance of $1,000.",Kind="Wallet",Goal=1000},
    },
}
