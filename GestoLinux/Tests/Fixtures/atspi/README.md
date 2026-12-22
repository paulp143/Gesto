# AT-SPI fixtures

`brave-simple.json` and `brave-login.json` are the two trees recorded in spike S4 (Brave, local test pages), copied
unchanged from `tasks/spike-phase20.md`. They are cut down to the part below the node "document web": role, name and
the children that S4 printed.

What the recordings do not contain. No test invents it as if it were recorded; `AtspiPageTests` builds these parts
itself and marks them "harness":

- the value of the `URI` attribute of the document node (S4 only says that it was read correctly),
- the path from the registry through the application and the window to the document node,
- the application name that Brave registers on the AT-SPI bus (the query does not use it),
- the state bits of the window and of the document (the query needs ACTIVE and SHOWING),
- the tree before it is filled (S4 only says that it is empty at first, and that it appeared once after
  `GetRelationSet` on the window, as a hint and not as a proof),
- the exact D-Bus call that reads `URI` (the code uses `org.a11y.atspi.Document.GetAttributeValue("URI")`) and the
  event signatures (`object:state-changed:selected`, `object:selection-changed`,
  `object:property-change:accessible-name`, `document:load-complete`).

The identifiers of the browsers other than `brave-browser` (`ChromiumBrowsers`) are not recorded either.
