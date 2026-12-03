import XCTest

/// Drives the app to each screen the help page shows and captures it, so
/// `scripts/help_screenshots.sh` can retake every help screenshot with one
/// command (`docs/help/SCREENSHOTS.md`).
///
/// Each capture is an `XCUIScreen` screenshot added to the result bundle as
/// a PNG attachment named `help-<file>`, where `<file>` is the screenshot's
/// file name in `docs/help/` without `.jpg`. The script exports them, shrinks
/// them with `sips` and puts them in place. Nothing here touches `docs/`.
///
/// Skipped unless `WKT_HELP_SHOTS=1` reaches the test runner (the script
/// passes `TEST_RUNNER_WKT_HELP_SHOTS=1` to xcodebuild), so CI and an
/// ordinary `scripts/test.sh` run report them as skipped, never as passed.
///
/// The data: `-WKTUITest` seeds the screenshot demo (pets Nala and Beef, two
/// weeks of walks, four saved routes around Central Park) and gives Find
/// Routes its Times Square stub routes; `-WKTDemo` is the how-to videos'
/// clean start (no pets) in downtown Raleigh, which is inside the bundled
/// trail pack. The script grants location and moves the simulator along
/// Central Park West, so a walk has distance and a line to save.
///
/// The fixed sleeps before a capture are settle waits (animations, map
/// tiles), named at each call; every step first waits for the screen it is
/// about to act on, so a wrong screen fails before its capture.
final class HelpScreenshotTests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        try super.setUpWithError()
        try XCTSkipUnless(ProcessInfo.processInfo.environment["WKT_HELP_SHOTS"] == "1",
                          "Help screenshot run: runs only with WKT_HELP_SHOTS=1 "
                          + "(xcodebuild TEST_RUNNER_WKT_HELP_SHOTS=1), so CI never runs it")
        continueAfterFailure = false
        // Permission alerts only; the script grants location up front, so this
        // is a fallback. A notification banner also arrives here; ignore it.
        addUIInterruptionMonitor(withDescription: "Permission alert") { alert in
            guard alert.elementType == .alert else { return false }
            // firstMatch: iOS 27 lists each alert button twice (see SmokeTests).
            for title in ["Allow While Using App", "Allow Once", "Allow", "OK"] where alert.buttons[title].firstMatch.exists {
                alert.buttons[title].firstMatch.tap()
                return true
            }
            return false
        }
        app = XCUIApplication()
    }

    override func tearDown() {
        app?.terminate()
        super.tearDown()
    }

    // MARK: - Helpers

    private func launch(_ arguments: [String]) {
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(el("home.statCard").waitForExistence(timeout: 30), "Home must be up after launch")
    }

    /// An element by identifier, whatever type SwiftUI surfaces it as.
    private func el(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func button(labelContains text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Captures the whole screen as the help screenshot `name` (its file in
    /// docs/help/ without .jpg), after `settle` seconds for animations to end.
    private func capture(_ name: String, settle: UInt32 = 2) {
        // Settle wait: springs, sheet slides and map tiles finish drawing.
        sleep(settle)
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(data: shot.pngRepresentation, uniformTypeIdentifier: "public.png")
        attachment.name = "help-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Tab bar buttons by visible title: iOS 26 drops identifiers set on `Tab`.
    private func selectTab(_ title: String) {
        let tab = app.tabBars.buttons[title].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 15), "The \(title) tab is missing")
        tab.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: tab)
        XCTAssertEqual(XCTWaiter().wait(for: [selected], timeout: 10), .completed, "The \(title) tab did not select")
    }

    /// Custom-styled buttons can report not hittable while being tappable.
    private func forceTap(_ element: XCUIElement) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// Swipes Home up until `element` sits clear of the tab bar.
    private func scrollIntoView(_ element: XCUIElement, maxSwipes: Int = 6) {
        let visibleBottom = app.windows.firstMatch.frame.maxY - 120
        var swipes = 0
        while element.frame.maxY > visibleBottom && swipes < maxSwipes {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
    }

    /// Scrolls so `element`'s top edge sits at `y` points from the top of the
    /// screen, by slow drags that hold before lifting (no fling), so a capture
    /// shows a chosen part of a long screen instead of wherever a swipe stops.
    private func place(_ element: XCUIElement, topAt y: CGFloat) {
        let window = app.windows.firstMatch
        for _ in 0..<6 {
            let delta = element.frame.minY - y
            if abs(delta) < 6 { return }
            let step = max(-450, min(450, delta))
            // Near the left edge, clear of buttons: a drag that starts on one
            // can select it (a challenge's Activity switched to Run that way).
            let start = window.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: 8, dy: step > 0 ? 650 : 200))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -step)),
                        withVelocity: .slow, thenHoldForDuration: 0.4)
        }
    }

    /// The seeded crew, which `-WKTUITest` adds after Home first draws.
    private func waitForSeededCrew() {
        XCTAssertTrue(el("home.manageCrew").waitForExistence(timeout: 20),
                      "The -WKTUITest seed must give Home a crew (Nala and Beef)")
    }

    /// Home > Walk > Start Walk, then waits until the walk has some distance.
    private func startWalk(minimumMetres: Double) {
        let walkTile = app.buttons["home.tile.walk"]
        XCTAssertTrue(walkTile.waitForExistence(timeout: 15), "Home's Walk tile is missing")
        forceTap(walkTile)
        let start = app.buttons["home.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5), "Home's Start button is missing")
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: start)
        XCTAssertEqual(XCTWaiter().wait(for: [hittable], timeout: 10), .completed, "Start Walk never became tappable")
        start.tap()
        XCTAssertTrue(el("session.root").waitForExistence(timeout: 30), "Start Walk must open the walk screen")
        allowLocationIfAsked()
        waitForDistance(minimumMetres)
    }

    /// The location prompt sits in springboard, and the interruption monitor
    /// only runs on the next interaction; a test that next waits makes none.
    /// The script grants location first, so this only fires on a new simulator.
    private func allowLocationIfAsked() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow While Using App"].firstMatch
        if allow.waitForExistence(timeout: 3) { allow.tap() }
    }

    private func waitForDistance(_ minimumMetres: Double) {
        let distance = el("session.root").descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'distance: '")).firstMatch
        XCTAssertTrue(distance.waitForExistence(timeout: 10), "The walk's distance tile is missing")
        let walked = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (Self.metres(fromDistanceLabel: distance.label) ?? 0) >= minimumMetres
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [walked], timeout: 240), .completed,
                       "The walk recorded no distance (\(distance.label)). The simulator's location must be "
                       + "moving: scripts/help_screenshots.sh starts `simctl location … start` first")
    }

    /// Distance in metres from the distance tile's label ("distance: 0.12 mi").
    private static func metres(fromDistanceLabel label: String) -> Double? {
        let parts = label.replacingOccurrences(of: "distance: ", with: "").split(separator: " ")
        guard parts.count == 2, let value = Double(parts[0].replacingOccurrences(of: ",", with: "")) else { return nil }
        switch parts[1] {
        case "mi": return value * 1609.344
        case "ft": return value * 0.3048
        case "km": return value * 1000
        case "m":  return value
        default:   return nil
        }
    }

    private func typeInto(_ field: XCUIElement, _ text: String) {
        let canHit = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: field)
        XCTAssertEqual(XCTWaiter().wait(for: [canHit], timeout: 10), .completed, "The text field never became tappable")
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "Tapping the field must raise the keyboard")
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)
        XCTAssertEqual(XCTWaiter().wait(for: [focused], timeout: 10), .completed, "The text field must have focus")
        field.typeText(text)
    }

    private func openMyRoutes() {
        let mine = app.buttons["home.myRoutes"]
        XCTAssertTrue(mine.waitForExistence(timeout: 15), "Home must show My Routes")
        scrollIntoView(mine)
        forceTap(mine)
        XCTAssertTrue(app.navigationBars["Saved Items"].waitForExistence(timeout: 10), "My Routes must open Saved Items")
    }

    // MARK: - 01 Your first walk (and the walk screens other articles use)

    /// start-walk-in-progress, pets-walk-more-panel-crew-on, start-finish-your-walk,
    /// start-walk-complete, routes-summary-save-as-custom-route,
    /// routes-route-name-prompt.
    func test_help_01_walk() {
        launch(["-WKTUITest"])
        waitForSeededCrew()
        startWalk(minimumMetres: 150)
        capture("start-walk-in-progress")

        let more = app.buttons["session.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 5), "The walk screen's More is missing")
        more.tap()
        XCTAssertTrue(app.staticTexts["Crew on this walk"].waitForExistence(timeout: 10),
                      "More must show Crew on this walk")
        capture("pets-walk-more-panel-crew-on")
        more.tap()

        let finish = el("session.finish")
        XCTAssertTrue(finish.waitForExistence(timeout: 5), "The walk screen's Finish is missing")
        finish.press(forDuration: 1.4)
        let confirm = app.buttons["session.confirmFinish"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Holding Finish must ask to finish")
        capture("start-finish-your-walk")
        confirm.tap()

        XCTAssertTrue(el("summary.root").waitForExistence(timeout: 15), "Finishing must show the summary")
        capture("start-walk-complete", settle: 3)

        let save = app.buttons["Save as Custom Route"]
        var swipes = 0
        while !save.isHittable && swipes < 8 {
            el("summary.root").swipeUp(velocity: .slow)
            swipes += 1
        }
        XCTAssertTrue(save.exists, "A recorded walk's summary must offer Save as Custom Route")
        capture("routes-summary-save-as-custom-route")
        save.tap()

        let name = app.textFields["Route name…"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), "Save as Custom Route must ask for a name")
        typeInto(name, "West Drive Stroll")
        capture("routes-route-name-prompt")
    }

    // MARK: - 02 A clean start: Home, and adding a first pet

    /// start-home-start-an-activity, pets-home-crew-add-your-dog,
    /// pets-add-a-pet-form. `-WKTDemo`: one walk and no pets, so Home's
    /// Recent activity is short and its Crew offers Add your dog.
    func test_help_02_clean_start() {
        launch(["-WKTDemo"])
        XCTAssertTrue(app.buttons["home.start"].waitForExistence(timeout: 15), "Home must offer Start")
        capture("start-home-start-an-activity", settle: 3)

        let addDog = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Add your dog'")).firstMatch
        XCTAssertTrue(addDog.waitForExistence(timeout: 15), "Home's Crew must offer Add your dog with no pets")
        // Unscrolled: Add your dog is already on the first screen.
        capture("pets-home-crew-add-your-dog")
        forceTap(addDog)

        XCTAssertTrue(app.navigationBars["My Pets"].waitForExistence(timeout: 10), "Add your dog must open My Pets")
        let add = button(labelContains: "Add a Pet")
        XCTAssertTrue(add.waitForExistence(timeout: 10), "My Pets must offer Add a Pet")
        add.tap()
        XCTAssertTrue(app.navigationBars["Add a Pet"].waitForExistence(timeout: 10), "Add a Pet must open its form")
        capture("pets-add-a-pet-form")
    }

    // MARK: - 03 The crew: rings, My Pets, a pet's week

    /// pets-home-crew-rings, pets-my-pets-list, pets-my-pets-toggles,
    /// pets-pet-detail-last-7-days.
    func test_help_03_crew() {
        launch(["-WKTUITest"])
        waitForSeededCrew()
        let manage = el("home.manageCrew")
        place(el("home.statCard"), topAt: 120)
        forceTap(manage)
        XCTAssertTrue(app.navigationBars["My Pets"].waitForExistence(timeout: 10), "Manage must open My Pets")
        let toggles = app.switches
        XCTAssertTrue(toggles.element(boundBy: 1).waitForExistence(timeout: 10), "My Pets must list both seeded pets")
        capture("pets-my-pets-list")

        // Beef starts off; switched on, both pets show on Home's crew.
        let beef = toggles.element(boundBy: 1)
        let before = beef.value as? String
        // On the switch itself, at its trailing end; the row's centre is its label.
        beef.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        let flipped = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in (beef.value as? String) != before },
                                                object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [flipped], timeout: 10), .completed, "Beef's switch must turn on")
        capture("pets-my-pets-toggles")

        app.navigationBars["My Pets"].buttons.firstMatch.tap()
        let nala = button(labelContains: "Nala,")
        XCTAssertTrue(nala.waitForExistence(timeout: 10), "Back must return to Home, with Nala's crew row")
        XCTAssertTrue(button(labelContains: "Beef,").waitForExistence(timeout: 10), "Beef must join Home's crew")
        // The Today card just under the status bar: crew rows mid-screen,
        // and nothing cut off behind the clock.
        place(el("home.statCard"), topAt: 58)
        capture("pets-home-crew-rings")

        forceTap(nala)
        XCTAssertTrue(app.staticTexts["Last 7 days"].waitForExistence(timeout: 10),
                      "Nala's row must open her detail with Last 7 days")
        capture("pets-pet-detail-last-7-days")
    }

    // MARK: - 04 Challenges: the form

    /// challenges-community-start-a-challenge, challenges-new-challenge-form,
    /// challenges-goal-options. The list, detail and share screens need a
    /// challenge in CloudKit's public database, so they stay manual.
    func test_help_04_challenge_form() {
        launch(["-WKTUITest"])
        selectTab("Community")
        XCTAssertTrue(el("community.root").waitForExistence(timeout: 30), "Community must open")
        let startChallenge = app.buttons["Start a challenge"]
        XCTAssertTrue(startChallenge.waitForExistence(timeout: 15), "Community must offer Start a challenge")
        capture("challenges-community-start-a-challenge", settle: 4)
        startChallenge.tap()

        let name = app.textFields["challenge.create.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 15), "Start a challenge must open the New Challenge form")
        capture("challenges-new-challenge-form")

        let distance = app.buttons["Distance"].firstMatch
        XCTAssertTrue(distance.waitForExistence(timeout: 5), "The form must offer a Distance goal")
        distance.tap()
        XCTAssertTrue(app.staticTexts["Distance goal"].waitForExistence(timeout: 5),
                      "A Distance goal must list its distances")
        // Goal type just under the bar, so the choice and its options both show.
        place(app.staticTexts["Goal type"].firstMatch, topAt: 130)
        capture("challenges-goal-options")
    }

    // MARK: - 05 Saved routes and a guided walk

    /// routes-home-my-routes, routes-saved-route-detail, routes-guided-walk-on-route.
    func test_help_05_saved_route() {
        launch(["-WKTUITest"])
        waitForSeededCrew()
        let mine = app.buttons["home.myRoutes"]
        XCTAssertTrue(mine.waitForExistence(timeout: 15), "Home must show My Routes")
        // The Routes heading just under the status bar.
        place(mine, topAt: 150)
        capture("routes-home-my-routes")

        openMyRoutes()
        let row = button(labelContains: "Central Park Loop")
        XCTAssertTrue(row.waitForExistence(timeout: 10), "The seeded Central Park Loop must be listed")
        row.tap()
        let start = el("routes.detailStart")
        XCTAssertTrue(start.waitForExistence(timeout: 10), "The saved route must offer Start")
        capture("routes-saved-route-detail", settle: 5)

        forceTap(start)
        let anyway = app.buttons["routes.startFarAnyway"]
        if anyway.waitForExistence(timeout: 3) { anyway.tap() }
        // A guided start can land minimised behind the list; the mini tile opens it.
        let miniTile = el("accessory.miniTile")
        if !el("session.root").waitForExistence(timeout: 15), miniTile.exists { forceTap(miniTile) }
        XCTAssertTrue(el("session.root").waitForExistence(timeout: 30), "Start must open the guided walk")
        allowLocationIfAsked()
        waitForDistance(60)
        capture("routes-guided-walk-on-route", settle: 4)
    }

    // MARK: - 06 Build a route

    /// routes-build-route-map-with-waypoints, routes-save-route-name-sheet.
    /// `-WKTDemo`, as in the how-to video: under `-WKTUITest` the builder's
    /// map opened zoomed in on open water and the second leg never routed.
    func test_help_06_build_route() {
        launch(["-WKTDemo"])
        openMyRoutes()
        let add = app.buttons["New route"]
        XCTAssertTrue(add.waitForExistence(timeout: 5), "Saved Items must have the + (New route) button")
        add.tap()
        XCTAssertTrue(app.navigationBars["Build Route"].waitForExistence(timeout: 10), "+ must open the route builder")
        let map = app.maps.firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 10), "The builder's map is missing")
        // Map settle: the builder centres on the walker before the first tap.
        sleep(3)
        let points = [CGVector(dx: 0.3, dy: 0.2), CGVector(dx: 0.62, dy: 0.18),
                      CGVector(dx: 0.7, dy: 0.4), CGVector(dx: 0.38, dy: 0.45)]
        for (index, offset) in points.enumerated() {
            map.coordinate(withNormalizedOffset: offset).tap()
            if index > 0 {
                XCTAssertTrue(app.switches["Loop"].waitForExistence(timeout: 30),
                              "The builder must route the new leg and offer Loop")
            }
        }
        XCTAssertTrue(app.staticTexts["4"].waitForExistence(timeout: 10), "Four taps must make four points")
        let saveRoute = app.buttons["Save Route"]
        XCTAssertTrue(saveRoute.waitForExistence(timeout: 30), "Four points must make a route that can be saved")
        capture("routes-build-route-map-with-waypoints", settle: 3)

        saveRoute.tap()
        XCTAssertTrue(app.navigationBars["Save Route"].waitForExistence(timeout: 10), "Save Route must ask for a name")
        typeInto(app.textFields.firstMatch, "Lake Path")
        capture("routes-save-route-name-sheet")
    }

    // MARK: - 07 Find Routes

    /// routes-routes-tab-find-routes, routes-results-panel. `-WKTDemo`, as in
    /// the how-to video: real loops from downtown Raleigh (needs the network);
    /// `-WKTUITest`'s stub lists one route named "Test Route".
    func test_help_07_find_routes() {
        launch(["-WKTDemo"])
        selectTab("Routes")
        let findRoutes = app.buttons["routes.findRoutes"]
        XCTAssertTrue(findRoutes.waitForExistence(timeout: 30), "Routes must show Find Routes")
        capture("routes-routes-tab-find-routes", settle: 4)
        findRoutes.tap()
        XCTAssertTrue(el("routes.resultsPanel").waitForExistence(timeout: 60), "Find Routes must list routes")
        XCTAssertTrue(app.buttons["routes.routeCard"].firstMatch.waitForExistence(timeout: 10), "No route card listed")
        capture("routes-results-panel", settle: 4)
    }

    // MARK: - 08 Trails

    /// routes-trails-list. `-WKTDemo`: downtown Raleigh, inside the bundled trail pack.
    func test_help_08_trails() {
        launch(["-WKTDemo"])
        selectTab("Routes")
        let picker = el("routes.modePicker")
        XCTAssertTrue(picker.waitForExistence(timeout: 30), "Routes must show the Routes | Trails picker")
        picker.buttons["Trails"].tap()
        XCTAssertTrue(el("routes.trailsPanel").waitForExistence(timeout: 15), "Trails must open its list")
        XCTAssertTrue(app.buttons["routes.trailCard"].firstMatch.waitForExistence(timeout: 20),
                      "No trails listed near the demo location")
        capture("routes-trails-list", settle: 4)
    }
}
