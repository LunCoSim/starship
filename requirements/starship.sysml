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
    constraint def ShipBurnTime { in burnS : Real; burnS >= 10.0 and burnS <= 14.0; }
    constraint def CatchSpeed { in speedMps : Real; speedMps >= 0.0 and speedMps <= 3.0; }
    constraint def RailsHold { in heldS : Real; in offsetM : Real; in shakeMps2 : Real; heldS >= 60.0 and offsetM >= 0.0 and offsetM <= 3.0 and shakeMps2 >= 0.0 and shakeMps2 <= 0.5; }
    constraint def PeakLoad { in weights : Real; weights >= 0.9 and weights <= 2.0; }
    constraint def SwingAngle { in degrees : Real; degrees >= 0.0 and degrees <= 6.0; }
    constraint def PropellantLeft { in tonnes : Real; tonnes >= 5.0; }
    constraint def ClearOfTower { in metres : Real; metres >= 5.0; }

    constraint def ArrivesWhereLandingStarts { in metres : Real; in speedMps : Real; metres >= 0.0 and metres <= 100.0 and speedMps >= 0.0 and speedMps <= 20.0; }
    constraint def CloseToFlight15 { in firstErrorS : Real; in secondErrorS : Real; firstErrorS >= 0.0 and firstErrorS <= 30.0 and secondErrorS >= 0.0 and secondErrorS <= 30.0; }
    constraint def SameClimb { in metres : Real; in shipKm : Real; metres >= 0.0 and metres <= 2000.0 and shipKm >= 100.0; }
    constraint def OrbitOfFlight15 { in highErrorKm : Real; in lowErrorKm : Real; highErrorKm >= 0.0 and highErrorKm <= 15.0 and lowErrorKm >= 0.0 and lowErrorKm <= 15.0; }
    constraint def ReentryLikeFlight15 { in errorS : Real; in loadG : Real; errorS >= 0.0 and errorS <= 120.0 and loadG > 0.5 and loadG <= 4.0; }
    constraint def SamePropellant { in tonnes : Real; tonnes >= 0.0 and tonnes <= 5.0; }

    requirement def BoosterBurn {
        doc /* The booster landing burn shall last 22 to 26 s from the first engine to cutoff. Rationale: Flights 5 and 7 burned for 24 s. Verification: test. */
        require BoosterBurnTime;
    }
    requirement def ShipBurn {
        doc /* The ship landing burn shall last 10 to 14 s from the first engine to cutoff. Rationale: Flight 15 burned for 12 s. Verification: test. */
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
        doc /* The booster shall burn 13, then 5, then 3 engines; with one centre engine out it shall burn 12, then 5, then 2. The ship shall burn 3, then 2, then 1. Rationale: the sequences seen on Flights 15 and 16 and described for the design. Verification: test. */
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
        doc /* The boostback burn shall end and the landing shall start within 30 s of the times of Flight 15, 182 s and 370 s. Rationale: Flight 16 has no published timeline; Flight 15 flew the same vehicles from the same pad. Verification: test. */
        require CloseToFlight15;
    }
    requirement def StagingHandover {
        doc /* After staging the two stages shall fly apart, each under its own model. When the tower catches the booster, 409 s after liftoff, the ship shall be above 100 km, still on its way to orbit, and the next part shall take it over within 2 km, 20 m/s and 10 t. Rationale: on every flight the ship burned until about 8 minutes after liftoff, long after the booster's landing began. Verification: test. */
        require SameClimb;
    }
    requirement def Orbit {
        doc /* The ship shall reach the orbit of Flight 15, 278 by 276 km, within 15 km. Rationale: Flight 16 was reported at about 275 km. Verification: test. */
        require OrbitOfFlight15;
    }
    requirement def ShipTimes {
        doc /* Engine cutoff and the end of the insertion burn shall be within 30 s of Flight 15, 489 s and 1590 s. Verification: test. */
        require CloseToFlight15;
    }
    requirement def Reentry {
        doc /* The time from 120 km to the start of the landing shall be within 120 s of the 1290 s of Flight 15, with no more than 4 g. Rationale: Flight 15 for the time; study limit for the load. Verification: test. */
        require ReentryLikeFlight15;
    }
    requirement def PropellantHandover {
        doc /* The far flight shall end with the propellant its landing scene starts with, within 5 t. Rationale: the parts must make one flight. Verification: test. */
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
        }
    }
    verification def OrbitReached {
        subject design : Recovery;
        objective {
            verify orbit;
            verify shipTimes;
        }
    }
    verification def ShipReturned {
        subject design : Recovery;
        objective {
            verify boosterReturn;
            verify reentry;
            verify propellantHandover;
        }
    }

    part spaceflightNow : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://spaceflightnow.com/2026/12/22/double-catch-historic-milestone-for-spacexs-revolutionary-starship-launcher/"; }
    part flight5 : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://en.wikipedia.org/wiki/Starship_flight_test_5"; }
    part flight7 : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://en.wikipedia.org/wiki/Starship_flight_test_7"; }
    part flight15 : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://en.wikipedia.org/wiki/Starship_flight_test_15"; }
    part dlr : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://doi.org/10.1007/s12567-025-00625-8"; }
    part study : EvidenceSource { attribute redefines role = EvidenceSourceRole::StudyAssumption; attribute redefines locator = "docs/MODEL.md"; }
    part boosterBurnEvidence : RequirementEvidence { ref redefines targetRequirement = boosterBurn; ref part redefines sources = (flight5, flight7); }
    part shipBurnEvidence : RequirementEvidence { ref redefines targetRequirement = shipBurn; ref part redefines sources = (flight15); }
    part boosterTimesEvidence : RequirementEvidence { ref redefines targetRequirement = boosterTimes; ref part redefines sources = (flight15); }
    part orbitEvidence : RequirementEvidence { ref redefines targetRequirement = orbit; ref part redefines sources = (flight15, spaceflightNow); }
    part shipTimesEvidence : RequirementEvidence { ref redefines targetRequirement = shipTimes; ref part redefines sources = (flight15); }
    part reentryEvidence : RequirementEvidence { ref redefines targetRequirement = reentry; ref part redefines sources = (flight15, study); }
    part boosterReturnEvidence : RequirementEvidence { ref redefines targetRequirement = boosterReturn; ref part redefines sources = (study); }
    part stagingHandoverEvidence : RequirementEvidence { ref redefines targetRequirement = stagingHandover; ref part redefines sources = (study); }
    part propellantHandoverEvidence : RequirementEvidence { ref redefines targetRequirement = propellantHandover; ref part redefines sources = (study); }
    part softCatchEvidence : RequirementEvidence { ref redefines targetRequirement = softCatch; ref part redefines sources = (study); }
    part onTheRailsEvidence : RequirementEvidence { ref redefines targetRequirement = onTheRails; ref part redefines sources = (spaceflightNow); }
    part railLoadEvidence : RequirementEvidence { ref redefines targetRequirement = railLoad; ref part redefines sources = (study); }
    part swingEvidence : RequirementEvidence { ref redefines targetRequirement = swing; ref part redefines sources = (study); }
    part propellantMarginEvidence : RequirementEvidence { ref redefines targetRequirement = propellantMargin; ref part redefines sources = (study); }
    part towerClearanceEvidence : RequirementEvidence { ref redefines targetRequirement = towerClearance; ref part redefines sources = (study); }
    part engineSequenceEvidence : RequirementEvidence { ref redefines targetRequirement = engineSequence; ref part redefines sources = (spaceflightNow, flight15, dlr); }
}
