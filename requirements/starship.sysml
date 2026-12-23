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
    part def Recovery {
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

    part spaceflightNow : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://spaceflightnow.com/2026/12/22/double-catch-historic-milestone-for-spacexs-revolutionary-starship-launcher/"; }
    part flight5 : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://en.wikipedia.org/wiki/Starship_flight_test_5"; }
    part flight7 : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://en.wikipedia.org/wiki/Starship_flight_test_7"; }
    part flight15 : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://en.wikipedia.org/wiki/Starship_flight_test_15"; }
    part dlr : EvidenceSource { attribute redefines role = EvidenceSourceRole::Reference; attribute redefines locator = "https://doi.org/10.1007/s12567-025-00625-8"; }
    part study : EvidenceSource { attribute redefines role = EvidenceSourceRole::StudyAssumption; attribute redefines locator = "docs/MODEL.md"; }
    part boosterBurnEvidence : RequirementEvidence { ref redefines targetRequirement = boosterBurn; ref part redefines sources = (flight5, flight7); }
    part shipBurnEvidence : RequirementEvidence { ref redefines targetRequirement = shipBurn; ref part redefines sources = (flight15); }
    part softCatchEvidence : RequirementEvidence { ref redefines targetRequirement = softCatch; ref part redefines sources = (study); }
    part onTheRailsEvidence : RequirementEvidence { ref redefines targetRequirement = onTheRails; ref part redefines sources = (spaceflightNow); }
    part railLoadEvidence : RequirementEvidence { ref redefines targetRequirement = railLoad; ref part redefines sources = (study); }
    part swingEvidence : RequirementEvidence { ref redefines targetRequirement = swing; ref part redefines sources = (study); }
    part propellantMarginEvidence : RequirementEvidence { ref redefines targetRequirement = propellantMargin; ref part redefines sources = (study); }
    part towerClearanceEvidence : RequirementEvidence { ref redefines targetRequirement = towerClearance; ref part redefines sources = (study); }
    part engineSequenceEvidence : RequirementEvidence { ref redefines targetRequirement = engineSequence; ref part redefines sources = (spaceflightNow, flight15, dlr); }
}
