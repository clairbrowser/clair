# page-toolbar

## MODIFIED Requirements

### Requirement: The host's tooltip
Resting the pointer on the toolbar's host SHALL show the page's whole URL, without a user name or password, in a tooltip that goes along with the pointer. The tooltip SHALL be as wide as Clair's others at most, over up to ten lines. The placeholder SHALL have none.

#### Scenario: Whole URL
- **WHEN** the toolbar shows `example.com` for `https://example.com/docs?page=2`, and the pointer rests on the host and then moves along it
- **THEN** a tooltip reads `https://example.com/docs?page=2` and moves with the pointer until it leaves the host

#### Scenario: A long URL
- **WHEN** the pointer rests on the host of a page whose URL is far longer than the toolbar
- **THEN** the tooltip shows the URL over several lines, on the screen
