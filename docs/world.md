# The world

The task menus inside Find the object (`content/adventure.tres`) and Global motion (`content/motion_adventure.tres`). The child is a young alchemist. All story text lives in `content/`.

- **Find the object** offers [Ready to Study](study-desk.md), Bookshelf Match and [Make a Sandwich](sandwich.md). **Global motion** offers Steady Flow, Mixed Flow, Hidden Shapes, four [butterfly](butterflies.md) levels and three of [Play Ball](play-ball.md).
- **View:** the child's own filter ([vision profile](vision-profile.md)), normal unless staff set one; unchanged by progress.
- **Guide:** a yellow orb with an arrow at the edge of view, on the side of the place. It shows the way to the first place, and later to any place with a level the child has not yet seen open on a menu (once; no nagging). Facing a place (head left-right within 25°, held 0.5 s) enters it: turning the chair is enough, so it can be tested seated.
- The [workshop](workshop.md) starts with Everyday Objects. The Dots, Hidden Shapes, Butterflies, Play Ball and Turn to Fit open as the child plays.
- Each card shows its level's **picture** (`TaskLevel.picture`, `content/tasks/pictures/`) beside the title, so children who cannot read yet can choose; pointing at a card also says its title. Pictures are big, simple, high-contrast drawings made by `python3 tools/card_pictures.py`: change or add one there, then set it on the level.
- The menu unfolds 58 cm ahead and 12 cm below the eyes. Aim and pinch a card, pinch an arrow to scroll one row, or pinch and drag the scrollbar. The level to play next glows (the first not finished, or finished with more to climb), finished cards show a medal, and a gold bar shows how far up its [ladder](adaptive-levels.md) the child is.
- In Godot, open a resource in `content/tasks/` and expand **Levels**. Edit each level's **Title**, **Picture** and **Project**. Use the same Project value for levels in the same sequence. The menu numbers each project from L1. Keep an existing level's **Id** when renaming or reordering it.
- The task's **Play IDs** (`play_ids`) list the levels offered in ordinary play, in display order. An empty list offers all levels. The table task keeps [shelf and colour levels](tidy.md) in **Levels** for research and existing saves. Its **Play IDs** select the three Everyday Objects levels.
- Saves track completion by level ID. Onion teaches the first notebook placement in Ready to Study. A level's **Wish** and **Thanks** are what [the pet](pet.md) asks and answers in the workshop.
- **Tests:** `tests/scene_test.gd`, `tests/world_test.gd`, `tests/sim/test_world.py`: switch scenes, play both activities, retain progress, and reach every level button with three body sizes.

**Not yet:** furniture, checked on a headset.
