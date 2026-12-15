
func checkScorecards() throws {
    let cards = CourseScorecard.catalog
    precondition(cards.count >= 13)
    var identifiers = Set<String>()
    for card in cards {
        precondition(!card.tees.isEmpty)
        for name in [card.courseName] + card.aliases {
            precondition(CourseScorecard.matching(name)?.id == card.id, "Ambiguous layout: " + name)
        }
        for tee in card.tees {
            precondition(identifiers.insert(tee.id).inserted)
            let full = RoundScorecard(length: card.pars.count == 9 ? .nine : .eighteen, teeID: tee.id)
            let saved = try JSONEncoder().encode(full)
            let restored = try JSONDecoder().decode(RoundScorecard.self, from: saved)
            for hole in restored.holes {
                let detail = restored.holeDetails(hole)!
                precondition(detail.par == card.pars[hole - 1] && detail.yards == tee.yards[hole - 1])
                precondition((3...6).contains(detail.par) && detail.yards > 0)
            }
        }
    }
    for (course, tee, par, first, tenth) in [
        ("Flagstaff Ranch Golf Club", "Blue", 4, 433, 420),
        ("Prescott Golf Club", "White", 4, 336, 338),
        ("Tucson Country Club", "Red", 5, 442, 402)
    ] {
        let id = CourseScorecard.matching(course)!.tees.first { $0.name == tee }!.id
        let front = RoundScorecard(length: .nine, teeID: id)
        let back = RoundScorecard(length: .nine, isBackNine: true, teeID: id)
        precondition(front.holeDetails(1)! == (par, first) && front.holeDetails(10) == nil)
        precondition(back.holeDetails(10)! == (par, tenth) && back.holeDetails(1) == nil)
    }
    precondition(RoundScorecard(teeID: "missing").holeDetails(1) == nil)
    print("Passed", cards.count, "courses and", identifiers.count, "tee sets")
}

func checkJournal() {
    let course = "Palo Verde Golf Course"
    let place = SightingLocation(course: course, hole: 7)!
    let round = ActiveRound(course: course)!.recording(place)
    precondition(round.lastSavedHole == 7 && ActiveRound(course: course)!.lastSavedHole == nil)
    precondition(round.recording(nil).lastSavedHole == 7)
    let photos = (0..<7).map { URL(fileURLWithPath: "/test/\($0).jpg") }
    let entries = [
        SightingDetails(name: "Wren", location: place),
        SightingDetails(name: " wren ", location: place),
        SightingDetails(name: "Avocet", location: place),
        SightingDetails(name: " ", location: place),
        SightingDetails(name: "Finch", location: SightingLocation(course: "Other", hole: nil)),
        SightingDetails(name: "Swift", location: nil),
        SightingDetails(name: "Heron", location: nil, roundID: round.id)
    ]
    precondition(entries.filter { $0.isFreeRoam }.map { $0.name } == ["Swift"])
    precondition(!SightingDetails(name: nil, location: SightingLocation(course: "", hole: 3)).isFreeRoam)
    var details = Dictionary(uniqueKeysWithValues: zip(photos, entries))
    func guide() -> [BirdGroup] {
        BirdGroup.namedGroups(at: " palo  VERDE golf course ", sightings: photos, details: details)
    }
    precondition(guide().map { $0.name } == ["Avocet", "Wren"])
    precondition(guide()[1].photos == Array(photos.prefix(2)))
    details[photos[0]] = SightingDetails(name: "Wren", location: nil)
    precondition(guide()[1].photos == [photos[1]])
    print("Passed Free Roam, round reset and course wildlife grouping")
}

try checkScorecards()
checkJournal()
for region in BirdGuideRegion.allCases {
    precondition(!region.birds.isEmpty)
    for season in BirdGuideSeason.allCases {
        let seasonal = region.seasonalBirds(season)
        let all = region.birds + seasonal
        precondition(!seasonal.isEmpty && all.allSatisfy { !$0.id.isEmpty && !$0.fieldMark.isEmpty })
        precondition(Set(all.map { $0.id }).count == all.count, region.title)
    }
}
print("Passed both seasons for", BirdGuideRegion.allCases.count, "regions")
