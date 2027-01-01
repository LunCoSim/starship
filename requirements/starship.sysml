package Starship {
    private import ScalarValues::*;

    attribute def SourceLocator :> String;
    enum def EvidenceSourceRole { Reference; StudyAssumption; }
    part def EvidenceSource {
        attribute role : EvidenceSourceRole;
        attribute locator : SourceLocator;
    }
    part def RequirementEvidence {
        ref targetRequirement : SysML::RequirementUsage;
        ref part sources : EvidenceSource[0..*];
    }

    // Structure: one part per model in sim/models, wired in sim/scenes.
    part def LandingEngines;
    part def Aerodynamics;
    part def Guidance;
    part def Vehicle {
        part engines : LandingEngines;
        part aerodynamics : Aerodynamics;
        part guidance : Guidance;
    }
    part def CatchArms;
    part def FarFlight;
    part def Recovery {
        part farFlight : FarFlight;
        part booster : Vehicle;
        part ship : Vehicle;
        part arms : CatchArms;
    }
    part recovery : Recovery;

    constraint def NoFailedChecks { in failedChecks : Integer; failedChecks == 0 }
    constraint def BoosterBurnTime { in burnS : Real; burnS >= 22.0 and burnS <= 26.0; }
    constraint def ShipBurnTime { in burnS : Real; burnS >= 14.0 and burnS <= 20.0; }
    constraint def CatchSpeed { in speedMps : Real; speedMps >= 0.0 and speedMps <= 3.0; }
    constraint def RailsHold { in heldS : Real; in offsetM : Real; in shakeMps2 : Real; heldS >= 60.0 and offsetM >= 0.0 and offsetM <= 3.0 and shakeMps2 >= 0.0 and shakeMps2 <= 0.5; }
    constraint def PeakLoad { in weights : Real; weights >= 0.9 and weights <= 2.0; }
    constraint def SwingAngle { in degrees : Real; degrees >= 0.0 and degrees <= 6.0; }
    constraint def PropellantLeft { in tonnes : Real; tonnes >= 5.0; }
    constraint def ClearOfTower { in metres : Real; metres >= 5.0; }

    constraint def ArrivesWhereLandingStarts { in metres : Real; in speedMps : Real; metres >= 0.0 and metres <= 100.0 and speedMps >= 0.0 and speedMps <= 20.0; }
    constraint def CloseToFlight16 { in firstErrorS : Real; in secondErrorS : Real; firstErrorS >= 0.0 and firstErrorS <= 15.0 and secondErrorS >= 0.0 and secondErrorS <= 15.0; }
    constraint def SameClimb { in metres : Real; in speedMps : Real; in shipKm : Real; metres >= 0.0 and metres <= 2000.0 and speedMps >= 0.0 and speedMps <= 20.0 and shipKm >= 100.0; }
    constraint def OrbitOfFlight16 { in highErrorKm : Real; in lowErrorKm : Real; in tiltErrorDeg : Real; highErrorKm >= 0.0 and highErrorKm <= 20.0 and lowErrorKm >= 0.0 and lowErrorKm <= 20.0 and tiltErrorDeg >= 0.0 and tiltErrorDeg <= 0.2; }
    constraint def ReentryLikeFlight16 { in heightErrorKm : Real; in slowErrorS : Real; in landErrorS : Real; in loadG : Real; heightErrorKm >= 0.0 and heightErrorKm <= 3.0 and slowErrorS >= 0.0 and slowErrorS <= 60.0 and landErrorS >= 0.0 and landErrorS <= 60.0 and loadG > 0.5 and loadG <= 3.0; }
    constraint def AirLoadLikeFlight16 { in errorS : Real; in kpa : Real; errorS >= 0.0 and errorS <= 5.0 and kpa >= 20.0 and kpa <= 45.0; }
    constraint def TurnLikeFlight16 { in errorMin : Real; in turns : Real; errorMin >= 0.0 and errorMin <= 0.1 and turns >= 14.0 and turns <= 15.0; }
    constraint def HeldByItsPilot { in spaceDeg : Real; in airDeg : Real; in flapTravelDeg : Real; spaceDeg <= 3.0 and airDeg <= 6.0 and flapTravelDeg >= 90.0; }
    constraint def TurnedByGas { in turnedDeg : Real; in offDeg : Real; in gasKg : Real; in blownShare : Real; turnedDeg >= 90.0 and offDeg <= 8.0 and gasKg >= 20.0 and gasKg <= 2000.0 and blownShare <= 0.5; }
    constraint def HotStaged { in shipLitBeforeS : Real; in boosterEngines : Real; in partErrorS : Real; in allLitAfterS : Real; shipLitBeforeS >= 0.3 and shipLitBeforeS <= 3.0 and boosterEngines >= 5.0 and boosterEngines <= 5.0 and partErrorS <= 1.0 and allLitAfterS >= 3.0 and allLitAfterS <= 10.0; }
    constraint def BoosterHeld { in turnedDeg : Real; in offDeg : Real; in gasKg : Real; in finTravelDeg : Real; turnedDeg >= 150.0 and offDeg <= 3.0 and gasKg >= 100.0 and gasKg <= 3000.0 and finTravelDeg >= 30.0; }
    constraint def ShieldHolds { in tileK : Real; in steelK : Real; tileK >= 1000.0 and tileK <= 1590.0 and steelK >= 250.0 and steelK <= 1090.0; }
    constraint def SamePropellant { in tonnes : Real; tonnes >= 0.0 and tonnes <= 5.0; }

    requirement def BoosterBurn {
        doc /* The booster landing burn shall last 22 to 26 s from the first engine to cutoff. Rationale: Flights 5 and 7 burned for 24 s. Verification: test. */
        require BoosterBurnTime;
    }
    requirement def ShipBurn {
        doc /* The ship landing burn shall last 14 to 20 s from the first engine to cutoff. Rationale: the published timeline of Flight 16 has 18 s, with 3 to 2 engines after 10 s and 2 to 1 after 17 s. Verification: test. */
        require ShipBurnTime;
    }
    requirement def SoftCatch {
        doc /* The rails shall take a quarter of the weight at a descent speed of no more than 3 m/s. Rationale: study limit for the arms; the real limit is not published. Verification: test. */
        require CatchSpeed;
    }
    requirement def OnTheRails {
        doc /* Both catch points shall rest on their rails, within 3 m of the middle along the arms, stay there for 60 s and come to rest: over the last 10 s the centre of mass shall accelerate by no more than 0.5 m/s2. Rationale: the vehicle is caught only if it stays; a contact that buzzes ends in a drop. Verification: test. */
        require RailsHold;
    }
    requirement def RailLoad {
        doc /* The peak load on the rails shall stay below twice the vehicle weight. Rationale: study limit; the real limit is not published. Verification: test. */
        require PeakLoad;
    }
    requirement def Swing {
        doc /* After the catch the vehicle shall swing no more than 6 degrees from vertical. Rationale: clearance to the tower. Verification: test. */
        require SwingAngle;
    }
    requirement def PropellantMargin {
        doc /* At least 5 t of landing propellant shall remain at cutoff. Rationale: engines need propellant at the inlets; study limit. Verification: test. */
        require PropellantLeft;
    }
    requirement def TowerClearance {
        doc /* The hull shall never come closer than 5 m to the arm hinges. Rationale: tower safety. Verification: test, smallest distance over the flight. */
        require ClearOfTower;
    }
    requirement def EngineSequence {
        doc /* The booster shall burn 13, then 5, then 3 engines; with one centre engine out it shall burn 12, then 5, then 2. The ship shall burn 3, then 2, then 1; a ship so light that two engines at lowest throttle push more than its profile asks shall go from 3 to 1. Rationale: the sequences seen on Flights 15 and 16 and described for the design. Verification: test. */
        require NoFailedChecks;
    }
    requirement def MissReported {
        doc /* When the engines do not light, the twin shall report a miss and never a catch. Rationale: a twin that cannot fail shows nothing. Verification: test. */
        require NoFailedChecks;
    }

    requirement def LandingStart {
        doc /* The far flight shall end within 100 m and 20 m/s of the state its landing scene starts from. Rationale: the parts must make one flight; the landings are caught from starts at least this far off (docs/MODEL.md). Verification: test. */
        require ArrivesWhereLandingStarts;
    }
    requirement def BoosterTimes {
        doc /* The boostback burn shall end and the landing shall start within 15 s of the planned times of Flight 16, 182 s and 361 s. Rationale: SpaceX's plan has the burn at 2:25 to 3:02 and the catch at 6:29; the landing scene takes 28 s. Verification: test. */
        require CloseToFlight16;
    }
    requirement def StagingHandover {
        doc /* After staging the two stages shall fly apart, each under its own model. When the tower catches the booster, 389 s after liftoff, the ship shall be above 100 km, still on its way to orbit. Every part of the ship's flight shall start within 2 km and 20 m/s of where the part before it ended. Rationale: the ship was to burn until 8:08, long after the booster's catch at 6:29; the parts must make one flight. Verification: test. */
        require SameClimb;
    }
    requirement def Orbit {
        doc /* The ship shall reach a 275 km orbit within 20 km, tilted 30.49 degrees within 0.2 degrees. Rationale: Flight 16 was tracked at 264 x 275 km, tilted 30.5 degrees, the plane of Flight 15; the bulge of the Earth alone moves the highest and lowest point by 15 km. Verification: test. */
        require OrbitOfFlight16;
    }
    requirement def ShipTimes {
        doc /* Engine cutoff and the end of the insertion burn shall be within 15 s of the planned times of Flight 16, 488 s and 1576 s. Verification: test. */
        require CloseToFlight16;
    }
    requirement def Reentry {
        doc /* At the planned "Starship entry", 22:10:01, the ship shall be within 3 km of 81 km; it shall become transonic within 60 s of 22:29:07 and reach the start of its landing scene within 60 s of 22:31:41, 10 s before the planned landing burn, with no more than 3 g. Rationale: the planned timeline of Flight 16, with the height an independent model gives for it; study limit for the load. Verification: test. */
        require ReentryLikeFlight16;
    }
    requirement def LargestAirLoad {
        doc /* The largest air load of the climb shall come within 5 s of 58 s after liftoff, at 20 to 45 kPa. Rationale: the timeline of Flight 16; the range covers what large rockets see. Verification: test. */
        require AirLoadLikeFlight16;
    }
    requirement def TimeRoundTheEarth {
        doc /* The ship shall go round the Earth between 14 and 15 times before its deorbit burn, each turn within 0.1 min of 89.59 min. Rationale: the 275 km orbit of Flight 16. Verification: test. */
        require TurnLikeFlight16;
    }
    requirement def HeatShield {
        doc /* Through the reentry the hottest tile face shall stay below 1590 K and the steel behind it below 1090 K. Rationale: the reuse limit of the comparable NASA tile, and the temperature SpaceX gave for its steel. Verification: test. */
        require ShieldHolds;
    }
    requirement def Steering {
        doc /* From the deorbit burn to 2 km the ship's hull, which has inertia, shall stay within 3 deg of the attitude its path asks for in space and within 6 deg in gusty air, held by flaps that move at least 90 deg in all. Rationale: a ship that is only drawn at its attitude is not flown. The limits are our choice. Verification: test. */
        require HeldByItsPilot;
    }
    requirement def TurnInSpace {
        doc /* At true speed the gas jets alone shall turn the ship by at least 90 deg after the deorbit burn, never more than 8 deg off its path's attitude, with 20 to 2000 kg of gas and blowing for less than half of the time. Rationale: with its engines off nothing else turns a ship in space. The limits are our choice. Verification: test. */
        require TurnedByGas;
    }
    requirement def HotStaging {
        doc /* All of the ship's engines shall burn before the booster lets go, 140 s after liftoff, with five of the booster's engines still burning. All 33 shall burn again 3 to 10 s later. Rationale: Flight 16 was to drop to its inner engines at 2:18, to light the ship and part at 2:20 and to start boostback at 2:25. Verification: test. */
        require HotStaged;
    }
    requirement def BoosterSteering {
        doc /* From staging to its landing the booster's hull, which has inertia, shall turn round by at least 150 deg and stay within 3 deg of the attitude its path asks for, held by swivelling engines, 100 to 3000 kg of cold gas and grid fins that move at least 30 deg in all. Rationale: a booster that is only drawn at its attitude is not flown. The limits are our choice. Verification: test. */
        require BoosterHeld;
    }
    requirement def OverheatingReported {
        doc /* With a tile missing at the hottest place, the twin shall report steel above 1090 K. Rationale: a heat shield check that cannot fail shows nothing. Verification: test. */
        require NoFailedChecks;
    }
    requirement def PropellantHandover {
        doc /* Each part of the flight shall end with the propellant the next part starts with, within 5 t. Rationale: the parts must make one flight. Verification: test. */
        require SamePropellant;
    }
    requirement <'SS-001'> boosterBurn : BoosterBurn { subject design : Recovery; }
    requirement <'SS-002'> shipBurn : ShipBurn { subject design : Recovery; }
    requirement <'SS-003'> softCatch : SoftCatch { subject design : Recovery; }
    requirement <'SS-004'> onTheRails : OnTheRails { subject design : Recovery; }
    requirement <'SS-005'> railLoad : RailLoad { subject design : Recovery; }
    requirement <'SS-006'> swing : Swing { subject design : Recovery; }
    requirement <'SS-007'> propellantMargin : PropellantMargin { subject design : Recovery; }
    requirement <'SS-008'> towerClearance : TowerClearance { subject design : Recovery; }
    requirement <'SS-009'> engineSequence : EngineSequence { subject design : Recovery; }
    requirement <'SS-010'> missReported : MissReported { subject design : Recovery; }

    requirement <'SS-011'> boosterReturn : LandingStart { subject design : Recovery; }
    requirement <'SS-012'> boosterTimes : BoosterTimes { subject design : Recovery; }
    requirement <'SS-013'> stagingHandover : StagingHandover { subject design : Recovery; }
    requirement <'SS-014'> orbit : Orbit { subject design : Recovery; }
    requirement <'SS-015'> shipTimes : ShipTimes { subject design : Recovery; }
    requirement <'SS-016'> reentry : Reentry { subject design : Recovery; }
    requirement <'SS-017'> propellantHandover : PropellantHandover { subject design : Recovery; }
    requirement <'SS-018'> largestAirLoad : LargestAirLoad { subject design : Recovery; }
    requirement <'SS-019'> timeRoundTheEarth : TimeRoundTheEarth { subject design : Recovery; }
    requirement <'SS-020'> heatShield : HeatShield { subject design : Recovery; }
    requirement <'SS-021'> overheatingReported : OverheatingReported { subject design : Recovery; }
    requirement <'SS-022'> steering : Steering { subject design : Recovery; }
    requirement <'SS-023'> turnInSpace : TurnInSpace { subject design : Recovery; }
    requirement <'SS-024'> hotStaging : HotStaging { subject design : Recovery; }
    requirement <'SS-025'> boosterSteering : BoosterSteering { subject design : Recovery; }
    satisfy boosterBurn by recovery;
    satisfy shipBurn by recovery;
    satisfy softCatch by recovery;
    satisfy onTheRails by recovery;
    satisfy railLoad by recovery;
    satisfy swing by recovery;
    satisfy propellantMargin by recovery;
    satisfy towerClearance by recovery;
    satisfy engineSequence by recovery;
    satisfy missReported by recovery;

    satisfy boosterReturn by recovery;
    satisfy boosterTimes by recovery;
    satisfy stagingHandover by recovery;
    satisfy orbit by recovery;
    satisfy shipTimes by recovery;
    satisfy reentry by recovery;
    satisfy propellantHandover by recovery;
    satisfy largestAirLoad by recovery;
    satisfy timeRoundTheEarth by recovery;
    satisfy heatShield by recovery;
    satisfy steering by recovery;
    satisfy turnInSpace by recovery;
    satisfy overheatingReported by recovery;

    verification def BoosterCaught {
        subject design : Recovery;
        objective {
            verify boosterBurn;
            verify softCatch;
            verify onTheRails;
            verify railLoad;
            verify swing;
            verify propellantMargin;
            verify towerClearance;
            verify engineSequence;
        }
    }
    verification def BoosterCaughtAllEngines {
        subject design : Recovery;
        objective {
            verify boosterBurn;
            verify softCatch;
            verify onTheRails;
            verify railLoad;
            verify swing;
            verify propellantMargin;
            verify towerClearance;
            verify engineSequence;
        }
    }
    verification def BoosterCaughtInWind {
        subject design : Recovery;
        objective {
            verify boosterBurn;
            verify softCatch;
            verify onTheRails;
            verify railLoad;
            verify swing;
            verify propellantMargin;
            verify towerClearance;
            verify engineSequence;
        }
    }
    verification def ShipCaught {
        subject design : Recovery;
        objective {
            verify shipBurn;
            verify softCatch;
            verify onTheRails;
            verify railLoad;
            verify swing;
            verify propellantMargin;
            verify towerClearance;
            verify engineSequence;
        }
    }
    verification def ShipCaughtInWind {
        subject design : Recovery;
        objective {
            verify shipBurn;
            verify softCatch;
            verify onTheRails;
            verify railLoad;
            verify swing;
            verify propellantMargin;
            verify towerClearance;
            verify engineSequence;
        }
    }
    verification def ShipCaughtLight {
        subject design : Recovery;
        objective {
            verify shipBurn;
            verify softCatch;
            verify onTheRails;
            verify railLoad;
            verify swing;
            verify propellantMargin;
            verify towerClearance;
            verify engineSequence;
        }
    }
    verification def MissIsReported {
        subject design : Recovery;
        objective {
            verify missReported;
        }
    }

    verification def LaunchFlown {
        subject design : Recovery;
        objective {
            verify boosterReturn;
            verify boosterTimes;
            verify stagingHandover;
            verify propellantHandover;
            verify largestAirLoad;
            verify hotStaging;
            verify boosterSteering;
        }
    }
    verification def OrbitReached {
        subject design : Recovery;
        objective {
            verify stagingHandover;
            verify orbit;
            verify shipTimes;
            verify propellantHandover;
        }
    }
    verification def OrbitKept {
        subject design : Recovery;
        objective {
            verify stagingHandover;
            verify timeRoundTheEarth;
            verify propellantHandover;
        }
    }
    verification def ShipReturned {
        subject design : Recovery;
        objective {
            verify boosterReturn;
            verify reentry;
            verify propellantHandover;
            verify heatShield;
            verify steering;
        }
    }
    verification def ShipTurnedByGas {
        subject design : Recovery;
        objective {
            verify turnInSpace;
        }
    }
    verification def MissingTileIsReported {
        subject design : Recovery;
        objective {
            verify overheatingReported;
        }
    }

    part spaceflightNow : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://spaceflightnow.com/2026/12/22/double-catch-historic-milestone-for-spacexs-revolutionary-starship-launcher/"; }
    part flight5 : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://en.wikipedia.org/wiki/Starship_flight_test_5"; }
    part flight7 : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://en.wikipedia.org/wiki/Starship_flight_test_7"; }
    part flight15 : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://en.wikipedia.org/wiki/Starship_flight_test_15"; }
    part dlr : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://doi.org/10.1007/s12567-025-00625-8"; }
    part flight16Model : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://github.com/exoplanet5/Starship-FLT16"; }
    part tiles : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://tpsx.arc.nasa.gov/Material?id=1"; }
    part study : EvidenceSource { attribute redefines role = EvidenceSourceRole::StudyAssumption; attribute redefines locator = "docs/MODEL.md"; }
    part boosterBurnEvidence : RequirementEvidence { ref redefines targetRequirement = boosterBurn; ref part redefines sources = (flight5, flight7); }
    part shipBurnEvidence : RequirementEvidence { ref redefines targetRequirement = shipBurn; ref part redefines sources = (flight16Model); }
    part boosterTimesEvidence : RequirementEvidence { ref redefines targetRequirement = boosterTimes; ref part redefines sources = (flight16Model); }
    part orbitEvidence : RequirementEvidence { ref redefines targetRequirement = orbit; ref part redefines sources = (flight16Model, flight15, spaceflightNow); }
    part shipTimesEvidence : RequirementEvidence { ref redefines targetRequirement = shipTimes; ref part redefines sources = (flight16Model); }
    part reentryEvidence : RequirementEvidence { ref redefines targetRequirement = reentry; ref part redefines sources = (flight16Model, study); }
    part boosterReturnEvidence : RequirementEvidence { ref redefines targetRequirement = boosterReturn; ref part redefines sources = (study); }
    part stagingHandoverEvidence : RequirementEvidence { ref redefines targetRequirement = stagingHandover; ref part redefines sources = (study); }
    part propellantHandoverEvidence : RequirementEvidence { ref redefines targetRequirement = propellantHandover; ref part redefines sources = (study); }
    part largestAirLoadEvidence : RequirementEvidence { ref redefines targetRequirement = largestAirLoad; ref part redefines sources = (flight16Model); }
    part timeRoundTheEarthEvidence : RequirementEvidence { ref redefines targetRequirement = timeRoundTheEarth; ref part redefines sources = (flight16Model); }
    part steeringEvidence : RequirementEvidence { ref redefines targetRequirement = steering; ref part redefines sources = (study); }
    part turnInSpaceEvidence : RequirementEvidence { ref redefines targetRequirement = turnInSpace; ref part redefines sources = (study); }
    part heatShieldEvidence : RequirementEvidence { ref redefines targetRequirement = heatShield; ref part redefines sources = (tiles, study); }
    part softCatchEvidence : RequirementEvidence { ref redefines targetRequirement = softCatch; ref part redefines sources = (study); }
    part onTheRailsEvidence : RequirementEvidence { ref redefines targetRequirement = onTheRails; ref part redefines sources = (spaceflightNow); }
    part railLoadEvidence : RequirementEvidence { ref redefines targetRequirement = railLoad; ref part redefines sources = (study); }
    part swingEvidence : RequirementEvidence { ref redefines targetRequirement = swing; ref part redefines sources = (study); }
    part propellantMarginEvidence : RequirementEvidence { ref redefines targetRequirement = propellantMargin; ref part redefines sources = (study); }
    part towerClearanceEvidence : RequirementEvidence { ref redefines targetRequirement = towerClearance; ref part redefines sources = (study); }
    part engineSequenceEvidence : RequirementEvidence { ref redefines targetRequirement = engineSequence; ref part redefines sources = (spaceflightNow, flight15, dlr); }
}
