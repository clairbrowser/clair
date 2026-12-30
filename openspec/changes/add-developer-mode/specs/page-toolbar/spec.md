# Spec Delta

## MODIFIED Requirements

### Requirement: Sidebar toggle leads the toolbar
While the toolbar shows, the sidebar toggle SHALL be its first control, with the sidebar shown or hidden. The sidebar's top row SHALL then hold only the window controls. Over a developer mode page, where the developer bar shows instead, `developer-mode` SHALL say where the toggle is. The toggle's tooltip SHALL read "Hide sidebar" while the sidebar is shown and "Show sidebar" while it's hidden, with ⌘S.

#### Scenario: Sidebar shown
- **WHEN** a window shows the toolbar and the sidebar
- **THEN** the sidebar's top row shows only the window controls, and the toggle leads the toolbar

#### Scenario: Hiding from the toolbar
- **WHEN** the user clicks the toolbar's sidebar toggle
- **THEN** the sidebar hides, the card grows towards the leading edge, and the toggle stays first in the toolbar

#### Scenario: Going to a developer mode page
- **WHEN** the toolbar and the sidebar are shown and the user goes from a regular page to `http://localhost:3000/`
- **THEN** the toggle moves to the sidebar's top row, and back into the toolbar as the user returns to the regular page
