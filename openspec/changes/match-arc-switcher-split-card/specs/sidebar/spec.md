# Spec Delta

## ADDED Requirements

### Requirement: A history entry without a favicon
In the back and forward buttons' menus, the item of a page without a favicon SHALL show the square of "A menu item without a favicon" in the favicon's place, as in Arc, and the page's favicon once it arrives.

#### Scenario: A page without a favicon
- **WHEN** the user right-clicks back and the previous page has no favicon
- **THEN** its item shows the square, and its title lines up with the other items' titles
