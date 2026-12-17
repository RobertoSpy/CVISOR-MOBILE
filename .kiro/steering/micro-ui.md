---
inclusion: always
---

# Micro UI rules (React web and Flutter mobile)

Every interface change in `frontend/` and in the Flutter app (`~/Desktop/CVisor-mobile`) follows these 13 rules. They are not optional polish: a screen that breaks one of them is unfinished. Apply them to new UI and to any existing UI you touch. The only exceptions are listed under "Exceptions" below.

Use the shared primitives instead of writing one-off animations:

- React: `frontend/src/shared/components/motion/` (components and hooks) and the `ui-motion` section of `frontend/src/app/globals.css`. `framer-motion` is already a dependency.
- Flutter: `lib/core/ui/motion.dart` in the mobile repo.

## Timing tokens

| Token | Value | Used for |
|---|---|---|
| press | 120 ms ease-out down, 200 ms back | rule 1 |
| fast | 200 ms, cubic-bezier(0.2, 0.8, 0.2, 1) | labels, icons, small state changes |
| base | 300 ms, same curve | tab indicator, icon morph, expand, slide, reorder |
| count | 600 ms ease-out | number counter |
| undo window | 5 s | rule 13 |

## The rules

1. **Button press.** Every pressable control (buttons, chips, tabs, icon buttons, tappable cards and rows) scales from 1.00 to 0.96 while pressed and springs back on release. Disabled controls do not scale. Web: the global `:active` rule in `globals.css`, so plain `<button>` elements get it too. Flutter: wrap custom tappables in `Pressable`; the shared buttons already use it.
2. **Tab indicator.** Tabs, segmented controls and bottom navigation draw the selection with one indicator whose position and width animate together (`base`) when the tab changes. Never swap the background from one tab to the next. Web: `useSlidingIndicator` / `data-slide-indicator`. Flutter: `SlidingTabIndicator`.
3. **Number counter.** A number that changes on screen (credits, points, counts, stats, totals) counts from its old value to the new one (`count`), and from 0 on first appearance. Always `font-variant-numeric: tabular-nums` (Flutter: `FontFeature.tabularFigures()`) so the width does not jump. Web: `<AnimatedNumber>`. Flutter: `AnimatedNumber`.
4. **Expanding cards.** "Show more", details and accordions grow the card that is already on screen (height animates, `base`). Do not replace it with another element, a modal or a page, so people keep their place. Web: `<Expandable>` (or framer `layout`). Flutter: `ExpandableCard` / `AnimatedSize`.
5. **Magnetic buttons.** Only buttons marked magnetic lean toward the mouse while it moves over them (at most 6 px, strength 0.3), only on hover with a fine pointer, never while pressed, and they return to rest when the mouse leaves. Web: `<Magnetic>`. Flutter (web and desktop): `Magnetic`.
6. **Mouse spotlight.** A spotlight surface lights the exact point under the cursor: the gradient center is the pointer position, with no offset and no easing on the position. Web: `useSpotlight` / `.ui-spotlight`. Flutter: `Spotlight`.
7. **Icon morphing.** When an icon changes meaning (menu and close, plus and check, play and pause, expand and collapse, like and liked), the old icon rotates out to +45° while the new one rotates in from -45°, with a cross-fade and a slight scale, over `base`. Web: `<MorphIcon>`. Flutter: `MorphIcon`.
8. **Expanding buttons.** Icon buttons that have a label show it only when someone needs it: on `:hover` and `:focus-visible` the button widens and the label fades in (`fast`). The accessible name is always present (`aria-label` / `Semantics` / `Tooltip`). Web: `.ui-expand-btn`. Flutter: `ExpandingIconButton`.
9. **Slide direction.** Going forward (deeper page, next step, next tab) slides the new view in from the right. Going back slides it in from the left. This applies to phone navigation and to web step flows, wizards and in-page panels where the direction is meaningful. Web: `<DirectionalSlide>`. Flutter: `directionalPage` / `DirectionalSwitcher`.
10. **Animated sorting.** When rows change order (sort, filter, a new ranking, a status move), every row moves from its old position to its new one (`base`) so users can follow each move. Web: framer `layout` on rows inside `<AnimatedList>`. Flutter: `AnimatedReorderList`.
11. **Drag and drop.** While the user is still dragging, the other items move out of the way to show where the item will land. Never wait for the drop. Web: framer `Reorder`. Flutter: `ReorderableListView` with the shared proxy decorator.
12. **Interruptible animations.** If someone changes their mind halfway, the animation retargets from where it is right now. Never queue animations, never block input until an animation ends, and never `await` an animation before accepting the next action. Use CSS transitions, framer springs and Flutter implicit animations, which all retarget. Avoid CSS `@keyframes` for anything the user can reverse.
13. **Animated undo.** When the user deletes an item from a list, it collapses and fades out of the list. A toast with "Anulează" / "Undo" stays for the undo window. Undo animates the item back into the same spot. The destructive request is sent only when the window closes (or immediately if the screen is left). Web: `useUndoableDelete`. Flutter: `UndoableDelete`.

## Accessibility

- Respect reduced motion: `prefers-reduced-motion: reduce` on the web, `MediaQuery.disableAnimations` in Flutter. Movement is replaced by an instant change or a short fade; counters show the final value at once; magnetic and spotlight effects are off.
- Animations never hide focus, never move the element under the pointer during a press, and never change layout of unrelated content.

## Exceptions

- Deletions that cannot be undone on the server or that have legal weight (account deletion, issued documents, signed contracts, revoked certificates) keep their confirmation dialog instead of rule 13.
- Printed and exported documents (CV, PDF sheets, `@media print`) have no motion.
- Do not animate numbers inside form inputs, tables of figures the user is editing, or legal and financial documents.
