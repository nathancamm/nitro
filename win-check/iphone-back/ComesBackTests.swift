import ArdiaCoreKit
import ArdiaShell
import Foundation
import Testing
import WebKit
@testable import ArdiaRuntime
@testable import ArdiaWeb

@Suite("What a page still has when it comes back", .serialized, .loadsPages, .timeLimit(.minutes(5)))
struct ComesBackTests {
  static let form = "<title>Form</title><style>body{height:6000px}</style><input id=f><textarea id=t></textarea>"

  static func report(_ name: String, _ view: WKWebView?) async -> String {
    guard let view else { return "BACK \(name): no page" }
    let ask = "JSON.stringify({path: location.pathname, field: document.getElementById('f')?.value, area: document.getElementById('t')?.value, y: Math.round(scrollY), length: history.length, seen: document.visibilityState})"
    let page = (try? await view.evaluateJavaScript(ask)) as? String ?? "no answer"
    return "BACK \(name): \(page) list \(StoppedHistoryMoveTests.places(view))"
  }

  static func settled(_ view: WKWebView, _ path: String) async throws {
    try await StoppedHistoryMoveTests.until(path, view) {
      guard !view.isLoading, view.url?.path() == path else { return false }
      return await PageTitleCommitTests.answers(view, "document.readyState == 'complete'")
    }
    try await Task.sleep(for: .seconds(2))
  }

  static func fill(_ view: WKWebView) async throws {
    _ = try await view.evaluateJavaScript("for (const id of ['f', 't']) { document.getElementById(id).focus(); document.execCommand('insertText', false, 'typed ' + id) } document.activeElement.blur(); scrollTo(0, 1500); 1")
    try await Task.sleep(for: .seconds(1))
  }

  @Test("park, close and reopen, launch again", arguments: ["park", "close", "launch"])
  func comesBack(way: String) async throws {
    let server = try await SiteServer()
    defer { server.stop() }
    server.pages["/one"] = "<title>One</title><p>One"
    server.pages["/form"] = Self.form
    let scratch = try Scratch()
    defer { scratch.remove() }
    let saved = scratch.root.appending(path: "web", directoryHint: .isDirectory)
    var (runtime, _) = await scratch.openRuntime()
    var model = AppModel(core: runtime)
    var session = ClearOnLeavingTests.session(in: saved)
    session.attach(model)
    let window = try PageWindow()
    defer { window.close() }

    _ = try runtime.apply(.open(url: server.address("/one").absoluteString, isPrivate: false, fromAnotherApp: false), nowMs: 1)
    model.refreshTabs()
    session.sync(with: model.tabs)
    var core = try #require(model.selectedTab)
    let id = core.id
    let tab = session.show(core)
    try window.show(tab)
    let view = try #require(tab.webView)
    try await Self.settled(view, "/one")
    tab.load(try server.address("/form"))
    try await Self.settled(view, "/form")
    try await Self.fill(view)
    print(await Self.report("\(way) before", view))

    if way == "park" {
      let plain = WKWebView(frame: view.frame)
      try window.show(plain)
      plain.interactionState = view.interactionState
      try await Self.settled(plain, "/form")
      print(await Self.report("WebKit alone after", plain))
      plain.removeFromSuperview()
      session.parkLive()
      try await Task.sleep(for: .seconds(1))
    } else if way == "close" {
      try await Task.sleep(for: .seconds(1))
      model.closeTab(id: id)
      session.sync(with: model.tabs)
      try await Task.sleep(for: .seconds(1))
      let change = try runtime.changeTabs { try $0.tabs.reopenClosedTab(id: id, nowMs: 5) }
      print("BACK reopened \(change.reopenedIds == [id])")
      model.refreshTabs()
      session.sync(with: model.tabs)
    } else {
      session.sceneDidEnterBackground()
      await session.sessions.flushed()
      tab.discard()
      await runtime.close()
      (runtime, _) = await scratch.openRuntime()
      model = AppModel(core: runtime)
      session = ClearOnLeavingTests.session(in: saved)
      session.attach(model)
      session.sync(with: model.tabs)
    }
    core = try #require(model.tabs.tabs.first { $0.id == id })
    print("BACK \(way): the core has \(URL(string: core.url)?.path() ?? "nothing")")
    let again = session.show(core)
    try window.show(again)
    let shown = try #require(again.webView)
    try await Self.settled(shown, "/form")
    print(await Self.report("\(way) after", shown))
    again.discard()
    await runtime.close()
  }
}
