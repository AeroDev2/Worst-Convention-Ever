-- Worst Convention Ever | v1.1.43
-- Tunable defaults; server remains authoritative.
local C = {
    Version = "v1.1.43",
    TransactionFeel={Enabled=true,NPCBrowseSeconds=.55,Radius=36,CustomerCommentChance=.08,CustomerShowSeconds=1.1},
    StartingMoney = 400,
    MaxMoney = 100000000,
    MaxItemCount = 100,
    DataStoreName = "WorstConventionEver_Player_v1",
    SaveInStudio = true, -- Separate test-only stores; never the live profile namespace.
    StudioDataStoreName = "WorstConventionEver_Studio_Player_v1",
    StudioTradeJournalName = "WorstConventionEver_Studio_Trades_v1",
    SaveInterval = 45,
    LeaseSeconds = 180,
    Startup={StudioProbeTimeout=8,JoinTimeout=55,ReadyRetry=2},
    -- Journal-backed trading: enable in a private published test place first.
    AllowPersistentPeerSales = false,
    -- Machine-only live checkout can be enabled independently after a two-player
    -- private published test verifies the existing durable transaction journal.
    -- Studio test profiles / session-only games already support it.
    AllowPersistentMachineSales = false,
    TradeJournalName = "WorstConventionEver_Trades_v1",
    TradeDecisionSeconds = 75,
    TradeMaxLines = 5,
    MaxTradeCash = 5000,
    MaxTradeQuantity = 25,
    PeerOfferSeconds = 30,
    PeerDistance = 18,

    -- Real physical elevators and temporary body-only ragdolls.
    Elevator={Enabled=true,Speed=10,DoorSeconds=0.9,DwellSeconds=4,TickSeconds=0.05,
        LevelTolerance=0.18,StopSpeed=0.65,LevelSettleSeconds=0.25,TravelGrace=12,
        LoadMassAllowance=1000,MaxTravel=700,MaxCars=16,MaxFloors=32,MaxCabinParts=350,SessionSeconds=90,
        PlatformFloors=5,PlatformRise=15},
    Ragdoll={Enabled=true,SampleSeconds=0.1,FallDistance=18,FallSpeed=38,MinAirSeconds=0.2,
        RecoverSeconds=2.5,SettleSeconds=0.5,SettleSpeed=10,MaxPlayerCorpses=8,PlayerCorpseSeconds=7,
        NPCCorpseFreezeSeconds=0}, -- no fall damage or respawn delay added

    ConventionEvents = {
        Enabled=true, AutoRun=false, StartupDelay=30, MaxParticipants=4, MaxSiteSamples=144,
        SignupSeconds=35, JoinRadius=48,
        DanceReset=1.4, DanceCueSeconds=2.5, DanceCues=5,
        DanceCash=20, DancePrize="souvenir_keychain",
        BattlePrep=20, BattleSeconds=130, BattleCash=90, BattlePrize="tiny_trophy",
        Schedule={{Id="DanceBattle",Hour=10},{Id="MedievalBattle",Hour=14},{Id="DanceBattle",Hour=18}},
    },
    DayMinutes = 24,
    InitialHour = 9,
    CurfewStart = 23,
    CurfewEnd = 6,
    DealerOpen = 9,
    DealerClose = 20,
    InteractionDistance = 12,
    DeskSessionSeconds = 45,
    HotelPrice = 250,
    RoomCheckInterval = 0.5,
    HotelAccess = {MaxTrusted=20, MaxInvites=12, InviteSeconds=120, ControlSeconds=300},
    Decor = {Grid=0.5, MaxPlaced=48, MaxIndex=200, MaxTemplateParts=64, EditSeconds=300},
    TravelCooldown=8,
    DefaultRig = "R6", -- also set the place Avatar Settings to R6 for the first native spawn
    RigSwitchCooldown=10,
    FirstPerson={Enabled=true,HeadYaw=70,BodyStart=60,HipTilt=15,PitchLimit=85,SendInterval=.10,RemoteRange=120},
    Hotbar={Enabled=true,SlotSize=72,SlotWidth=72,SlotHeight=72,SelectedScale=1.16,MaxPreviewParts=64},
    Avatar = {MirrorSeconds=180, Slots={"Hat","Shirt","Pants"}, BodyColors={
        mint={Name="Questionable Mint",R=112,G=209,B=163},
        lavender={Name="Convention Lavender",R=177,G=137,B=233},
        blue={Name="Corporate Blue",R=101,G=163,B=224},
        orange={Name="Unreasonably Orange",R=244,G=153,B=78},
        pink={Name="Obnoxious Pink",R=237,G=118,B=169},
    }},

    -- Free Roblox-published classic clothing templates, loaded once server-side.
    ClassicClothing={AutoLoadDefaults=true},
    -- Independent of R6/R15; classification comes from actual Roblox players.
    Identity={Enabled=true,PlayerDistance=75,NPCDistance=40},

    -- Optional welcome tutorial; all cash is in-game dollars.
    Welcome = {Enabled=true,SampleItem="normal_shirt",SamplePay=25,IntroCash=15,TargetRadius=90,GuideRefresh=4},
    Attendance = {
        SampleSeconds=5, IdleGrace=90, QualifySeconds=120,
        -- Repeatable 7-visit streak; one missed UTC day is forgiven.
        ReturnCash={15,20,25,30,35,45,70}, ReturnGraceDays=1,
        LifetimeStore="WorstConventionEver_ActiveTime_v1",WeeklyStore="WorstConventionEver_WeeklyTime_v1",
        BoardRefresh=60, WriteInterval=5, MaxQueue=128, PageSize=10,
        Rewards={
            {Key="day2_cash",Day=2,Cash=25},
            {Key="day3_souvenir",Day=3,Item="souvenir_keychain",Count=1},
            {Key="day5_cash",Day=5,Cash=75},
            {Key="day14_decoration",Day=14,Item="tiny_trophy",Count=1},
            -- Day 7 and 100 are badge milestones. Add day 30/60 items once designed.
        },
    },
    -- Native Roblox referrals: automatic cash for one qualified invite per guest.
    -- Store strictly separate from account/Studio stores; no Studio grants.
    Invites={Enabled=true,Cash=75,ActiveSeconds=120,MaxRewarded=100,
        SyncSeconds=60,RetrySeconds=20,StoreName="WorstConventionEver_Referrals_v1"},
    MiniEvents = {
        Enabled=true,FewPlayers=6,SoloMinDelay=20,SoloMaxDelay=35,BusyMinDelay=65,BusyMaxDelay=110,
        MaxActive=3,MaxSites=48,ViewRadius=70,SiteCooldown=30,IntroDelay={Outfit=2,Chase=12,Spill=35},
        ChaseSeconds=120,OutfitSeconds=100,HiddenDistance=100,ChaseCatchRadius=5,
        SpillItems={"suspicious_soda"},MaxSpilledItems=24,
        SpillCount=3,SpillSceneSeconds=3,OutfitSpeed=10,ChaseSpeed=18,ActorTick=0.2,
        SoloMinShoppers=12,SoloMaxGenerated=18,SoloRefresh=8,
    },
    Money = {
        Min = 5, Max = 25, CapPerPlayer = 4, GlobalCap = 64,
        RefreshSeconds = 14, Lifetime = 150,
        PickupDistance = 2.75, PickupVertical = 5.3, PickupTick = 0.12,
        MinSpawnDistance = 12, MaxSpawnDistance = 240,
    },
    Jobs = {
        StationRadius=10, PromptDistance=8, TickSeconds=0.25, IdleSeconds=65,
        ActionInterval=0.65, TimingGrace=0.30, MaxMistakes=3,
        OrderCooldown=4, FailedCooldown=5, MaxStations=24, MaxStationsPerSite=8,
    },
    -- Machines use in-game dollars ONLY. No Robux purchases or random paid prizes.
    Machines = {
        MaxOwned=4, MaxSites=60, MaxStock=60, MaxListings=9, MaxPrice=500,
        SessionSeconds=90, NPCMode="Simulated", NPCMinSeconds=40, NPCMaxSeconds=75,
        NPCShopRadius=75, MaxNPCVendingVisits=2, NPCProbability=0.80, PublicRefillSeconds=90,
        ClawCooldown=2, ClawAimSeconds=45, MaxActiveClaws=6, BrandMaxBytes=32, BrandCooldown=12,
        Types={
            Vending={Name="Vending machine",Cost=180,Capacity=24,Listings=9,Template="Vending",Brand="bureau"},
            Claw={Name="Claw machine",Cost=260,Capacity=16,Listings=4,Template="Claw",Brand="grabbag"},
        },
        Brands={
            bureau="Bureau of Snacks", grabbag="Grab Bag Incorporated", chaos="Chaos Corporation",
            overpriced="Unnecessarily Expensive", normal="Suspiciously Normal", misc="Miscellaneous Goods",
            spooky="Definitely Not Haunted", premium="Premium Disappointment",
        },
        -- Curated logo decal assets only; add your own approved texture IDs here.
        Logos={none={Name="No logo"}},
        Palettes={
            cherry={Name="Cherry",Main={204,49,70},Accent={255,223,147}},
            ocean={Name="Ocean",Main={36,107,168},Accent={137,229,230}},
            mint={Name="Mint",Main={49,157,120},Accent={207,255,217}},
            lavender={Name="Lavender",Main={117,82,178},Accent={238,196,255}},
            midnight={Name="Midnight",Main={45,47,59},Accent={244,191,62}},
            hazard={Name="Questionable Safety",Main={236,174,43},Accent={42,42,48}},
        },
        -- Wholesale cost is per unit; nil = owner supplies items from inventory.
        -- Suggested is the default selling price. Demand is the highest NPC price.
        Products={
            rochip_classic={Vending=true,Wholesale=4,Suggested=8,Demand=11},
            rochip_bbq={Vending=true,Wholesale=4,Suggested=8,Demand=11},
            rochip_cheddar={Vending=true,Wholesale=4,Suggested=8,Demand=11},
            rochip_nacho={Vending=true,Wholesale=4,Suggested=8,Demand=11},
            rochip_ranch={Vending=true,Wholesale=4,Suggested=8,Demand=11},
            rochip_hot={Vending=true,Wholesale=4,Suggested=8,Demand=11},
            robar_chocolate={Vending=true,Wholesale=4,Suggested=8,Demand=11},
            robar_caramel={Vending=true,Wholesale=4,Suggested=8,Demand=11},
            robar_pb={Vending=true,Wholesale=4,Suggested=8,Demand=11},
            suspicious_soda={Vending=true,Wholesale=4,Suggested=8,Demand=11},
            convention_water={Vending=true,Wholesale=3,Suggested=6,Demand=9},
            mystery_chips={Vending=true,Wholesale=5,Suggested=10,Demand=13},
            questionable_energy={Vending=true,Wholesale=7,Suggested=13,Demand=17},
            souvenir_keychain={Vending=true,Claw=true,Wholesale=8,Suggested=15,Demand=19},
            disaster_duck={Claw=true,Wholesale=9,Suggested=16,Demand=21},
            tiny_alien={Claw=true,Wholesale=11,Suggested=20,Demand=25},
            strange_plush={Claw=true,Wholesale=12,Suggested=21,Demand=26},
            terrible_hat={Vending=true,Claw=true,Suggested=28,Demand=35},
            convention_poster={Vending=true,Suggested=15,Demand=20},
        },
        Presets={
            OriginalSnacks={Type="Vending",Brand="bureau",Palette="cherry",Order={"rochip_classic","rochip_bbq","rochip_cheddar","rochip_nacho","rochip_ranch","rochip_hot","robar_chocolate","robar_caramel","robar_pb"},Stock={
                rochip_classic={Price=8,Stock=2},rochip_bbq={Price=8,Stock=2},rochip_cheddar={Price=8,Stock=2},rochip_nacho={Price=8,Stock=2},rochip_ranch={Price=8,Stock=2},rochip_hot={Price=8,Stock=2},robar_chocolate={Price=8,Stock=2},robar_caramel={Price=8,Stock=2},robar_pb={Price=8,Stock=2}}},
            Snacks={Type="Vending",Brand="bureau",Palette="cherry",Stock={
                suspicious_soda={Price=8,Stock=8}, convention_water={Price=6,Stock=8}, mystery_chips={Price=10,Stock=8}}},
            Souvenirs={Type="Vending",Brand="misc",Palette="ocean",Stock={
                souvenir_keychain={Price=15,Stock=8},questionable_energy={Price=13,Stock=8}}},
            Prizes={Type="Claw",Brand="grabbag",Palette="lavender",Stock={
                disaster_duck={Price=16,Stock=5},tiny_alien={Price=20,Stock=5},souvenir_keychain={Price=15,Stock=4}}},
        },
    },
    HatPickupCooldown = 90, -- per player, per marker (also used by clothing)
    Wholesale = {MinBatch=5, PriceMultiplier=0.75, EarlyHatOrders=true},
    Permits = {
        garments = {Name = "Permit to Distribute Excessive Headwear", Fee = 65, MissionKind = "PanelSuccess", Mission = "Pass a certification panel", Topic={Name="Headwear certification",Challenge="Fashion"}},
        medieval_armor = {Name="Permit to Distribute Historically Inaccurate Armor",Fee=65,MissionKind="PanelSuccess",Mission="Pass a certification panel", Topic={Name="Armor inspection certification",Challenge="Fashion"}, Requires="garments"},
        medieval_weapons = {Name="Permit for Inconvenient Medieval Weaponry",Fee=95,MissionKind="PanelSuccess",Mission="Pass a certification panel", Topic={Name="Sword safety (allegedly) certification",Challenge="Duel"}},
        lasers = {Name="Permit for Completely Unregulated Lasers",Fee=150,MissionKind="PanelSuccess",Mission="Pass a certification panel", Topic={Name="Laser risk assessment certification",Challenge="Laser"}, Requires="medieval_weapons"},
        magic = {Name="Permit for Highly Unnecessary Wizardry",Fee=135,MissionKind="PanelSuccess",Mission="Pass a certification panel",Topic={Name="Magical convention liability certification",Challenge="Magic"},Requires="medieval_weapons"},
        fish = {Name="Permit to Distribute Aerodynamic Fish",Fee=35,MissionKind="PanelSuccess",Mission="Pass a certification panel", Topic={Name="Aerodynamic fish handling certification",Challenge="Fish"}},
        paint = {Name="Permit for Unauthorized Decorative Decisions",Fee=50,MissionKind="PanelSuccess",Mission="Pass a certification panel", Topic={Name="Questionable mural demonstration certification",Challenge="Spray"}},
        spacegear = {Name="Permit for Unnecessary Space Equipment",Fee=95,MissionKind="PanelSuccess",Mission="Pass a certification panel", Topic={Name="Indoor spaceflight certification",Challenge="Fashion"}, Requires="garments"},
        pets = {Name="Permit to Add More Unsupervised Cats",Fee=160,MissionKind="PanelSuccess",Mission="Pass a certification panel", Topic={Name="Convention cat orientation certification",Challenge="Pet"}, Requires="fish"},
        grenades={Name="Permit for Unnecessarily Explosive Merchandise",Fee=190,MissionKind="PanelSuccess",Mission="Pass a grenade demonstration",Topic={Name="Convention grenade demonstration",Challenge="Grenade"},Requires="medieval_weapons"},
        toys={Name="Permit for Unsupervised Toys",Fee=35,MissionKind="PanelSuccess",Mission="Pass a toy demonstration",Topic={Name="Absolutely serious toy exhibition",Challenge="Toy"}},
        potions={Name="Permit for Unregulated Potions",Fee=130,MissionKind="PanelSuccess",Mission="Pass a potion demonstration",Topic={Name="Questionable potion demonstration",Challenge="Potion"},Requires="magic"},
        coils={Name="Advanced Permit for Breaking the Laws of Physics",Fee=850,MissionKind="PanelSuccess",Mission="Complete a coil obstacle demonstration",Topic={Name="Advanced coil athletics",Challenge="Coil"},Requires="potions"},
        furnishings = {Name="Permit to Supply Unnecessary Furniture", Fee=50, MissionKind="PanelSuccess", Mission="Pass a certification panel", Topic={Name="Aggressive interior decorating certification",Challenge="Furnish"}},
    },
    Booth = {MaxListings=10, LargeRentalPrice=80, RestockDefaultQuantity=3, SignDistance=100, MaxVisiblePerPile=16, MaxPrice=1000, NPCPriceMultiplier=2, Tick=3, NPCPurchaseCooldown=28,
        NPCBudget=180, NPCPremiumBudget=320, NPCPremiumEvery=4, BudgetRecharge=15, RechargeSeconds=60, ShopperRadius=90, MaxNPCs=32},
    Panel = {Rounds=3, Steps=3, GatherSeconds=12, RevealSeconds=4, AnswerSeconds=24, FeedbackSeconds=1.25, AnswerGrace=0.35, MaxFailures=1,
        Reward=45, StageRadius=22, AudienceRadius=35, AudienceCap=8, MinimumAudience=4, SpawnReserve=16, SpawnLifetime=180, InviteRadius=100, IdleReserve=5, InviteRetry=5, HostCooldown=60,
        RageSeconds=22, RageDamage=7, RageAttackCooldown=1.4, NPCWalkSpeed=12, NPCChaseSpeed=18,
        Topics={
            {Name="Advanced Hat Appreciation", Challenge="Fashion"},
            {Name="Competitive Shirt Folding", Challenge="Fold"},
            {Name="How to Wear Pants Incorrectly", Challenge="Fashion"},
            {Name="Tomfoolery Competition", Challenge="Tomfoolery", Entertainment=true, Description="Cheer, then fight. Attendees can hurt each other inside the room."},
            {Name="Thingamajig Exchange", Challenge="Exchange", Entertainment=true, Description="NPCs swap usable merchandise. Offer one held stock item to join."},
            {Name="Door Appreciation", Challenge="Door", Entertainment=true, Description="A normal door. Probably. Stay for the reveal and survive."},
            {Name="Rage bait 101", Challenge="RageBait", Entertainment=true, Description="Teach the crowd how to start pointless disputes."},
        },
    },
    SpecialNPCs = {VenueOwner={Enabled=true, RespawnSeconds=8, WalkSpeed=10, ObserveRadius=45, SpeakCooldown=7, InspectionSeconds=3}},
    Items = {
        rochip_classic={Name="ROChips Classic",Category="Snack",SellPrice=4,ShopPrice=8,Template="WCE_NativeSnack_rochip_classic",GearKind="Soda",NativeSnack=true},
        rochip_bbq={Name="ROChips BBQ",Category="Snack",SellPrice=4,ShopPrice=8,Template="WCE_NativeSnack_rochip_bbq",GearKind="Soda",NativeSnack=true},
        rochip_cheddar={Name="ROChips Cheddar",Category="Snack",SellPrice=4,ShopPrice=8,Template="WCE_NativeSnack_rochip_cheddar",GearKind="Soda",NativeSnack=true},
        rochip_nacho={Name="ROChips Nacho",Category="Snack",SellPrice=4,ShopPrice=8,Template="WCE_NativeSnack_rochip_nacho",GearKind="Soda",NativeSnack=true},
        rochip_ranch={Name="ROChips Ranch",Category="Snack",SellPrice=4,ShopPrice=8,Template="WCE_NativeSnack_rochip_ranch",GearKind="Soda",NativeSnack=true},
        rochip_hot={Name="ROChips Hot",Category="Snack",SellPrice=4,ShopPrice=8,Template="WCE_NativeSnack_rochip_hot",GearKind="Soda",NativeSnack=true},
        robar_chocolate={Name="Chocolate ROBar",Category="Snack",SellPrice=4,ShopPrice=8,Template="WCE_NativeSnack_robar_chocolate",GearKind="Soda",NativeSnack=true},
        robar_caramel={Name="Caramel ROBar",Category="Snack",SellPrice=4,ShopPrice=8,Template="WCE_NativeSnack_robar_caramel",GearKind="Soda",NativeSnack=true},
        robar_pb={Name="PB ROBar",Category="Snack",SellPrice=4,ShopPrice=8,Template="WCE_NativeSnack_robar_pb",GearKind="Soda",NativeSnack=true},
        stock_red_cap={Name="Red Roblox Cap",Category="Hat",WearSlot="Hat",Permit="garments",Template="StockRedCap",AssetId=48474313,SellPrice=32,ShopPrice=32,DisplayLimit=2},
        stock_visor={Name="Roblox Visor",Category="Hat",WearSlot="Hat",Permit="garments",Template="StockVisor",AssetId=2646473721,SellPrice=36,ShopPrice=36,DisplayLimit=2},
        suspicious_soda={Name="Suspicious soda",Category="Snack",SellPrice=4,ShopPrice=8,Template="SuspiciousSoda",GearKind="Soda",AssetId=38858219},
        convention_water={Name="Convention tap water",Category="Snack",SellPrice=3,ShopPrice=6,Template="ConventionWater"},
        mystery_chips={Name="Mystery-flavored chips",Category="Snack",SellPrice=5,ShopPrice=10,Template="MysteryChips"},
        questionable_energy={Name="Questionable energy drink",Category="Snack",SellPrice=7,ShopPrice=13,Template="QuestionableEnergy"},
        souvenir_keychain={Name="Souvenir of nothing",Category="Prize",SellPrice=8,ShopPrice=15,Template="SouvenirKeychain"},
        disaster_duck={Name="Disaster preparedness duck",Category="Prize",SellPrice=9,ShopPrice=16,Template="DisasterDuck"},
        tiny_alien={Name="Tiny unpaid alien",Category="Prize",SellPrice=11,ShopPrice=20,Template="TinyAlien"},
        terrible_hat = {Name = "Suspiciously normal hat", Category = "Hat", SellPrice = 20, ShopPrice = 30, Template = "TerribleHat", Permit = "garments", WearSlot = "Hat"},
        bucket_hat = {Name = "Unlicensed bucket hat", Category = "Hat", SellPrice = 35, ShopPrice = 48, Template = "BucketHat", Permit = "garments", WearSlot = "Hat"},
        mystery_hat = {Name = "Hat of unclear purpose", Category = "Hat", SellPrice = 50, ShopPrice = 65, Template = "MysteryHat", Permit = "garments", WearSlot = "Hat"},
        normal_shirt = {Name="Suspiciously normal shirt", Category="Shirt", SellPrice=30, ShopPrice=42, Template="NormalShirt", FoldColor={43,104,60}, WearSlot="Shirt"},
        questionable_shirt = {Name="Questionable promotional shirt", Category="Shirt", SellPrice=45, ShopPrice=60, Template="QuestionableShirt", FoldColor={190,52,40}, WearSlot="Shirt"},
        absurd_pants = {Name="Pants of dubious legitimacy", Category="Pants", SellPrice=40, ShopPrice=55, Template="AbsurdPants", FoldColor={42,42,45}, WearSlot="Pants"},
        denim_jacket = {Name="Suspiciously respectable jacket",Category="Shirt",SellPrice=35,ShopPrice=46,Template="DenimJacket", FoldColor={57,83,118},WearSlot="Shirt"},
        teal_shirt = {Name="Unreasonably teal shirt",Category="Shirt",SellPrice=30,ShopPrice=42,Template="TealShirt",WearSlot="Shirt",CatalogAssetId=382537702,FoldColor={39,139,143}},
        starburst_jacket = {Name="Emergency pastel jacket",Category="Shirt",SellPrice=36,ShopPrice=48,Template="StarburstJacket",WearSlot="Shirt",CatalogAssetId=398634295,FoldColor={157,150,162}},
        skater_pants = {Name="Professionally damaged trousers",Category="Pants",SellPrice=32,ShopPrice=44,Template="SkaterPants", FoldColor={70,74,82},WearSlot="Pants"},
        knight_helmet={Name="Historically Inaccurate Knight Helmet",Category="Armor",WearSlot="Hat",SellPrice=45,ShopPrice=62,Template="KnightHelmet",Permit="medieval_armor",AssetId=8252836184},
        space_helmet={Name="Indoor Astronaut Helmet",Category="Space",WearSlot="Hat",SellPrice=55,ShopPrice=76,Template="SpaceHelmet",Permit="spacegear",AssetId=26943926},
        classic_sword={Name="Convention-approved Extremely Unapproved Sword",Category="Weapon",GearKind="Sword",SellPrice=55,ShopPrice=75,Template="ClassicSword",Permit="medieval_weapons",AssetId=47433},
        meteor_staff={Name="REVAMP Meteor Staff",Category="Magic",GearKind="Magic",Spell="Meteor",SellPrice=120,ShopPrice=150,Template="MeteorStaff",Permit="magic",AssetId=7009496785,DisplayLimit=3},
        woodland_staff={Name="Staff Of The Woodlands",Category="Magic",GearKind="Magic",Spell="Woodland",SellPrice=100,ShopPrice=125,Template="WoodlandStaff",Permit="magic",AssetId=10452348262,DisplayLimit=3},
        ice_staff={Name="Staff Of Azure Ever Ice",Category="Magic",GearKind="Magic",Spell="Ice",PreviewQuarterTurn=true,SellPrice=110,ShopPrice=140,Template="IceStaff",Permit="magic",AssetId=7894228999,DisplayLimit=3},
        wind_staff={Name="Staff of the Wind",Category="Magic",GearKind="Magic",Spell="Wind",SellPrice=95,ShopPrice=115,Template="WindStaff",Permit="magic",AssetId=2779544337,DisplayLimit=3},
        laser_gun={Name="Laser of Questionable Legality",Category="Laser",GearKind="Laser",SellPrice=78,ShopPrice=105,Template="LaserGun",Permit="lasers",AssetId=10538574949},
        throwable_fish={Name="Aerodynamic Fish",Category="Fish",GearKind="Fish",SellPrice=20,ShopPrice=27,Template="ThrowableFish",Permit="fish",AssetId=70777886126586,DisplayLimit=3},
        spray_can={Name="Department of Bad Decisions Spray Can",Category="Paint",GearKind="Spray",SellPrice=25,ShopPrice=34,Template="SprayCan",Permit="paint",AssetId=24352070},
        convention_cat={Name="Unofficial Convention Cat",Category="Pet",GearKind="Pet",SellPrice=90,ShopPrice=122,Template="ConventionCat",Permit="pets",AssetId=7128039262,DisplayLimit=1},
        incendiary_grenade={Name="Incendiary grenade",Category="Grenade",GearKind="Grenade",Effect="Incendiary",Template="IncendiaryGrenade",AssetId=1191163916,Permit="grenades",SellPrice=52,ShopPrice=70,DisplayLimit=2},
        smoke_grenade={Name="Smoke grenade",Category="Grenade",GearKind="Grenade",Effect="Smoke",Template="SmokeGrenade",AssetId=5727059278,Permit="grenades",SellPrice=36,ShopPrice=48,DisplayLimit=2},
        bounce_grenade={Name="Convention grenade",Category="Grenade",GearKind="Grenade",Effect="Burst",Template="BurstGrenade",AssetId=6393767252,Permit="grenades",SellPrice=45,ShopPrice=60,DisplayLimit=2},
        toy_bear={Name="Teddy bear",Category="Toy",GearKind="Toy",Effect="Plush",Template="ToyBear",AssetId=329903824,Permit="toys",SellPrice=18,ShopPrice=24,DisplayLimit=2},
        toy_duck={Name="Rubber duck",Category="Toy",GearKind="Toy",Effect="Duck",Template="ToyDuck",AssetId=329903824,Permit="toys",SellPrice=16,ShopPrice=22,DisplayLimit=2},
        fusion_coil={Name="Fusion coil",Category="Coil",GearKind="Coil",Effect="Fusion",Template="FusionCoil",AssetId=15914747847,Permit="coils",SellPrice=165,ShopPrice=225,DisplayLimit=2},
        speed_coil={Name="Speed coil",Category="Coil",GearKind="Coil",Effect="Speed",Template="SpeedCoil",AssetId=5003973095,Permit="coils",SellPrice=140,ShopPrice=190,DisplayLimit=2},
        gravity_coil={Name="Gravity coil",Category="Coil",GearKind="Coil",Effect="Gravity",Template="GravityCoil",AssetId=12844140259,Permit="coils",SellPrice=150,ShopPrice=205,DisplayLimit=2},
        grow_potion={Name="Growth potion",Category="Potion",GearKind="Potion",Effect="Grow",Template="GrowPotion",AssetId=10599872585,Permit="potions",SellPrice=65,ShopPrice=86,DisplayLimit=2},
        shrink_potion={Name="Shrink potion",Category="Potion",GearKind="Potion",Effect="Shrink",Template="ShrinkPotion",AssetId=10599872585,Permit="potions",SellPrice=65,ShopPrice=86,DisplayLimit=2},
        heal_potion={Name="Healing potion",Category="Potion",GearKind="Potion",Effect="Heal",Template="HealPotion",AssetId=11460137833,Permit="potions",SellPrice=48,ShopPrice=65,DisplayLimit=2},
        hotel_rug = {Name="Extremely suspicious rug", Category="Decor", SellPrice=18, ShopPrice=24, Template="HotelRug", Permit="furnishings", NPCShop=false, Decor={Surface="Floor",X=4,Z=3,H=0.18,Color={155,74,116}}},
        floppy_chair = {Name="Unnecessarily fancy chair", Category="Decor", SellPrice=38, ShopPrice=50, Template="FloppyChair", Permit="furnishings", NPCShop=false, Decor={Surface="Floor",X=2.5,Z=2.5,H=3.5,Color={80,143,144}}},
        awkward_lamp = {Name="Awkward floor lamp", Category="Decor", SellPrice=26, ShopPrice=34, Template="AwkwardLamp", Permit="furnishings", NPCShop=false, Decor={Surface="Floor",X=1.5,Z=1.5,H=5,Color={242,182,80}}},
        questionable_plant = {Name="Plant of unknown origin", Category="Decor", SellPrice=22, ShopPrice=29, Template="QuestionablePlant", Permit="furnishings", NPCShop=false, Decor={Surface="Floor",X=2,Z=2,H=3,Color={91,164,101}}},
        convention_poster = {Name="Historic Worst Convention poster", Category="Decor", SellPrice=12, ShopPrice=16, Template="ConventionPoster", Permit="furnishings", NPCShop=false, Decor={Surface="Wall",X=2.5,Z=3.5,H=0.15,Color={211,157,66}}},
        mystery_art = {Name="Abstract administrative error", Category="Decor", SellPrice=25, ShopPrice=32, Template="MysteryArt", Permit="furnishings", NPCShop=false, Decor={Surface="Wall",X=3,Z=3,H=0.25,Color={114,106,199}}},
        strange_plush = {Name="Questionable convention plush", Category="Decor", SellPrice=15, ShopPrice=20, Template="StrangePlush", Permit="furnishings", NPCShop=false, Decor={Surface="Table",X=1.5,Z=1.5,H=1.5,Color={225,134,160}}},
        tiny_trophy = {Name="Award for attending the convention", Category="Decor", SellPrice=16, ShopPrice=22, Template="TinyTrophy", Permit="furnishings", NPCShop=false, Decor={Surface="Table",X=1,Z=1,H=1.75,Color={217,184,70}}},
    },

    -- Unarmed combat is deliberately lightweight. Existing player-on-player
    -- health-damage policy is unchanged by default; a hit can still react.
    Punch={Enabled=true,Range=6,MinDot=.15,VerticalRange=3,Cooldown=.75,Windup=.10,NPCDamage=6,PlayerDamage=0,
        AttackSeconds=.54,HitSeconds=.30},
    AttendeeCombat={RetaliationSeconds=28,LoseDistance=85,PunchRange=5.5,HealthMultiplier=.5,AimSpreadDegrees=7},
    Drops={Lifetime=90,MaxDrops=40,ClickRange=10,HintRange=4,HintCooldown=10},
    Projectiles={MaxActive=48, GunRange=425, LaserRange=425, MagicRange=425, LaserSpeed=230, AimDistance=500, ChargeSeconds=1.4, MaxChargeHold=15, ChargedDamage=1.8, ChargedSize=1.7, IcicleDelay=.55},
    CeilingLights={OnHour=18,OffHour=6,SearchAbove=8},
    Music={MasterGain=.45,RangeMultiplier=1.12,MaxSpeakers=24, MaxRooms=256, UpdateSeconds=.16, FadeSeconds=.48,
        DefaultVolume=.65, MinDistance=60, MaxDistance=260, MaxRoomReach=730, LeakDistance=155,
        RoomFillFraction=.48, RoomExtraRange=100, LegacyMinDistance=14, LegacyMaxDistance=115,
        TrackGapSeconds=.6, StartLeadSeconds=.35, EndFadeSeconds=.35,
        AdjacentVolume=.36, AdjacentLow=-1.5, AdjacentMid=-13, AdjacentHigh=-29},
    Gear = {MaxPersonalSlots=8, SodaHeal=10, SodaDrinkSeconds=1.2, MaxPets=6, MaxNPCPets=4, MaxPaintMarks=24, PaintLifetime=35, MaxToolParts=32, SwordDamage=12, LaserDamage=8, FishDamage=2, FishFlightSeconds=.4, FishRange=22, FishLifetime=20, MaxFlyingFish=20},
    EventSounds = {
        Fire={Id=516449725,Volume=0.32,Range=45,Loop=true},
        Extinguish={Id=9117986652,Volume=0.48,Range=42},
        Flood={Id=9120589946,Volume=0.32,Range=55,Loop=true},
        Quake={Id=9114222177,Volume=0.25,Range=0,Loop=true},
        Gun={Id=5871732627,Volume=0.35,Range=55},
        Sword={Id=9119746751,Volume=0.42,Range=55},
        Punch={Id=132504023010884,Volume=0.38,Range=32},
        Spill={Id=9113708113,Volume=0.55,Range=46},
        Drink={Id=9113708113,Volume=0.18,Range=18}, -- provisional can sound; replace with authored drink SFX
        Laser={Id=9118792735,Volume=0.4,Range=55},
        Fish={Id=9125701808,Volume=0.4,Range=35},
        Spray={Id=9117986652,Volume=0.22,Range=30},
        Footsteps={Path="rbxasset://sounds/action_footsteps_plastic.mp3",Volume=0.22,Range=38,Loop=true},
    },
    AutoOpportunities = {Enabled=true, Cash=true, Scenes=true, Disasters=true, Staff=true, MaxCashSites=36},
    Events = {
        FirstDelay = 45,
        MinDelay = 65, MaxDelay = 125,
        FireDuration = 95, MaxFires = 4, FireRadius = 9, FireDamage = 5,
        ExtinguishReward = 15, SprayRange=16, SprayPulses=3,
        FloodEnabled = false, FloodDuration = 42, FloodDamage = 3,
        EarthquakeDuration = 13, EarthquakeImpulse = 16,
    },
    Staff = {
        CheckInterval = 0.5,
        RepathSeconds = 2.5, SightDistance = 65, LoseDistance = 95,
        AttackDistance = 5, AttackDamage = 9, AttackCooldown = 1.5,
        MisconductDuration = 35, WalkSpeed = 11, ChaseSpeed = 19,
        MaxStaff = 16,
    },
}

-- The edit-mode kit importer writes a static catalog with stable keys.
-- Never load a Creator Store model or yield on a network request at startup.
local ok,kit=pcall(function() return require(script.Parent:WaitForChild("HatKitCatalog",5)) end)
if ok and type(kit)=="table" then
    for id,name in pairs(kit) do
        if type(id)=="string" and id:match("^kit_hat_%d+_%d+$") and type(name)=="string" and #name>0 and #name<=120 and not C.Items[id] then
            C.Items[id]={Name=name,Category="Hat",WearSlot="Hat",Permit="garments",Template=id,
                AssetId=4919187225,HatKit=true,SellPrice=40,ShopPrice=40,DisplayLimit=2}
            C.HatKitActive=true
        end
    end
end
-- Per-rig published stock Roblox clips. Gun/Laser use a brief tool-raise
-- and Fish a lunge provisionally; dedicated asset-specific actions can
-- be set here or on each merchandise model via WCE_AttackAnimationR6/R15.
C.WeaponAnimations={
    Sword={R6=32659706,R15=13978504790},
    Polearm={R6=32659703,R15=13978511983},
    -- Gun clips come from the dedicated stock musket animation slots.
    Laser={R6=125750867,R15=13842624036},
    Fish={R6=129967478,R15=12521002003},
    Magic={R6=128853357,R15=12521007694},
    -- Roblox default Animate toolnone clips: raised carrying arm while walking.
    Carry={R6=182393478,R15=507768375},
}
local weaponOK,weaponKit=pcall(function() return require(script.Parent:WaitForChild("WeaponKitCatalog",5)) end)
local prices={Sword=80,Polearm=105,Gun=140}
if weaponOK and type(weaponKit)=="table" then
    for id,entry in pairs(weaponKit) do
        if type(entry)=="table" and id=="kit_weapon_375294153_1670477343" then entry.Kind="Gun" end
        if type(id)=="string" and id:match("^kit_weapon_%d+_%d+$") and type(entry)=="table"
            and type(entry.Name)=="string" and #entry.Name>0 and #entry.Name<=120 and prices[entry.Kind] and not C.Items[id] then
            C.Items[id]={Name=entry.Name,Category="Weapon",Permit="medieval_weapons",GearKind=entry.Kind,
                WeaponKit=true,AssetId=927060151,Template=id,ShopPrice=prices[entry.Kind],SellPrice=prices[entry.Kind],
                DisplayLimit=1,LongDisplay=true}
        end
    end
end
-- The exact laser pack is imported in Studio Edit mode. Its persistent
-- StringValue catalog is map-owned, so Rojo never overwrites builder imports.
local laserOK,laserCatalog=pcall(function() return script.Parent:FindFirstChild("LaserPackCatalog") end)
if laserOK and laserCatalog then
    local n=0
    for _,entry in ipairs(laserCatalog:GetChildren()) do
        if n>=24 then break end
        local id=entry.Name
        if entry:IsA("StringValue") and id:match("^kit_laser_%d+_%d+$") and #entry.Value>0 and #entry.Value<=120
            and entry:GetAttribute("WCE_SourceAssetId")==119516335440824 and not C.Items[id] then
            local price=entry:GetAttribute("WholesaleBase")
            if type(price)~="number" or price~=price then price=110 end
            price=math.clamp(math.floor(price),95,160)
            C.Items[id]={Name=entry.Value,Category="Laser",Permit="lasers",GearKind="Laser",LaserKit=true,
                AssetId=119516335440824,Template=id,ShopPrice=price,SellPrice=math.floor(price*.82),DisplayLimit=1,LongDisplay=true}
            n+=1
        end
    end
end
local toyOK,toyCatalog=pcall(function() return script.Parent:FindFirstChild("ToyPackCatalog") end)
if toyOK and toyCatalog then
    local n=0
    for _,entry in ipairs(toyCatalog:GetChildren()) do
        if n>=16 then break end
        local id=entry.Name
        if entry:IsA("StringValue") and id:match("^kit_toy_%d+_%d+$") and #entry.Value>0 and #entry.Value<=120
            and entry:GetAttribute("WCE_SourceAssetId")==329903824 and not C.Items[id] then
            C.Items[id]={Name=entry.Value,Category="Toy",Permit="toys",GearKind="Toy",ToyKit=true,
                Effect=entry:GetAttribute("ToyEffect")=="Plush" and "Plush" or "Bounce",
                AssetId=329903824,Template=id,ShopPrice=26,SellPrice=22,DisplayLimit=2}
            n+=1
        end
    end
end
return C