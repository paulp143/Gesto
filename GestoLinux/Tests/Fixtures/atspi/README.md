# AT-SPI fixtures

`brave-simple.json` and `brave-login.json` are the two trees recorded in spike S4 (Brave, local test pages), copied
unchanged from `tasks/spike-phase20.md`. They are cut down to the part below the node "document web": role, name and
the children that S4 printed.

`brave-window.json` is the way from the registry to the document, recorded by the Brave section of the headless shell
tests (one window, one tab, a local test page; the port of the test server is arbitrary): the application, the window,
the five panels between them and the document, with the state bits that the browser reported for every node, the
number of applications and active windows, and the address of the page. It confirms the state bits that the query
reads (ACTIVE is bit 1, SHOWING is bit 25) and the call that reads the address
(`org.a11y.atspi.Document.GetAttributeValue("URI")`). No text of any node is in it.

What the recordings do not contain yet. No test invents it as if it were recorded; `AtspiPageTests` builds these
parts itself and marks them "harness":

- the trees of the other browsers, and the identifiers of the other Chromium browsers (`ChromiumBrowsers` knows
  only `brave-browser` from a recording),
- the document of an inactive tab. It was recorded that there is none: in a window with several tabs (two, and
  fifteen) the tree holds only the document of the active tab, and the inactive tabs do not show up as documents
  (the whole window has 141 nodes with one tab and 133 with two and with 15 tabs, for the agent's walk; a read takes
  about 30 ms). The tests with a document that is not shown (`SHOWING` missing) are therefore a precaution that no
  recording backs, and `AtspiPageTests` marks them "harness",
- the tree before it is filled (S4 only says that it is empty at first, and that it appeared once after
  `GetRelationSet` on the window, as a hint and not as a proof),
- the event signatures (`object:state-changed:selected`, `object:selection-changed`,
  `object:property-change:accessible-name`, `document:load-complete`).
