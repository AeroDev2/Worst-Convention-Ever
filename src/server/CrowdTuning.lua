-- WCE Crowd Repair v1.0.5 | Local tuning; original Config is not overwritten.
return {
    -- FLOOR CONFINEMENT (intentional): NPCs use the ENTIRE FIRST FLOOR —
    -- the ground level (floor Y~1, NPC root Y~4): the dealers den AND the
    -- open convention floor around it. FloorMaxY is a root-height ceiling:
    -- it sits above the first floor (roots Y~4) but well below the SECOND
    -- floor (floor Y~17, NPC root Y~20, where the SoloWalk markers are), so
    -- the stairs leading up are ignored — no route, waypoint or spawn above
    -- the ceiling is valid.
    --
    -- FUTURE UPDATE NOTE: in a future update NPCs WILL be allowed upstairs.
    -- When that day comes, raise FloorMaxY above the second floor's root
    -- height (Y~20) or set FloorLock=false. Until then keep it at 10:
    -- NPCs still sometimes get stuck on each other, so the stairs stay off
    -- limits TEMPORARILY.
    FloorLock=true, FloorMaxY=10, FloorMaxRise=3.5, FloorMaxDrop=6, UseNoWalkZones=true,
    GroundOnly=false, GroundTolerance=2.5, SpawnSpacing=5.5,
    MaxSpawnsPerRefresh=6, SpawnReuseSeconds=8,
    MoveTick=0.12, ThinkTick=0.85,
    MaxPathJobs=3, PathStartInterval=0.14, MaxPathFailures=3,
    RetryDelay=1.5, StuckSeconds=3.0, GoalChange=4,
    ShopperFraction=0.60, ShopperRange=600, TripMinSeconds=45, TripMaxSeconds=180,
    PurchaseCooldown=9, RepeatPurchaseSeconds=25, MinimumRecharge=45,
    BusyServerShoppers=8, FailedStandSeconds=12, StandServiceInterval=4, LocalCustomerRadius=28, VisitSwitchAfter=8,
    -- Population management, separate from transaction pacing.
    DenTargetFraction=0.55, ActiveDenTargetFraction=0.65,
    DenBrowseChance=0.90, DenMinDwell=35, MaxDenDwell=85, DenRotationGap=7,
    ExploreMinSeconds=10, ExploreMaxSeconds=20, ExploreDeadline=75,
    InitialHallMinSeconds=6, InitialHallMaxSeconds=12, HallRetrySeconds=12,
    ReturnRequestGap=4, BrowseMinSeconds=3, BrowseMaxSeconds=7,
    AllowOutdoorMarkers=false,
    -- Stand interaction uses a short server-validated radius, not table-side LOS.
    StandUseRadius=12, StandUseHeight=5, StandSessionSeconds=120,
    StandDisplayLimit=4, StandDisplayDistance=35,
    -- R6 body clearance, local geometry routing and destination distribution.
    AgentRadius=1, AgentHeight=5, WaypointSpacing=3,
    DirectRange=20, DirectHalfWidth=0.80, DirectFloorStep=0.9,
    HallGoalPenalty=36, ExitStaggerSeconds=2,
    StarterShirts=8, StarterPants=4, MaxShopBatch=10, MaxDealerBatch=10, StandBatch=3,
    ApproachMaxDistance=12, ApproachArrival=3, WalkUpRadius=8,
}
