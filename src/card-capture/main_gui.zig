const std = @import("std");
const rl = @import("raylib");
const builtin = @import("builtin");
const solitaire = @import("solitaire");
const solitaire_gui = @import("solitaire_gui");

const emscripten = std.os.emscripten;
const GameState = solitaire.rules.GameState;
const Card = solitaire.card.Card;

const gui_card = solitaire_gui.card;
const gui_ui = solitaire_gui.ui;
const gui_tutorial = solitaire_gui.tutorial;

const VisualCard = gui_card.VisualCard;
const TutorialStep = gui_tutorial.TutorialStep;
const TutorialState = gui_tutorial.TutorialState;

// --- Constants ---

const Config = struct {
    const screen_width = 600;
    const screen_height = 380;
    const target_fps = 60;
};

const Layout = struct {
    const card_w = 80;
    const card_h = 110;
    const card_spacing = 10;
    const margin_x = 25;
    const margin_y = 25; // Top margin for decks and cards
    const pad_x = 2 * card_spacing;
    const pad_y = 50;
    const select_lift = 6; // how far a selected hand card rises
    const hover_lift = 3; // how far a hovered hand card rises
    const deal_stagger = 0.1; // seconds between cards dealt to the field
    const delay_return_time = 0.5; // after DELAY, field draws wait for the card to reach the enemy deck
    const hand_deal_stagger = 0.04; // seconds between cards dealt to the hand
    const hand_flip_speed = 8; // hand cards flip quickly, done early in the move

    const field_x = margin_x + card_w + pad_x;
    const field_y = margin_y;
    const hand_x = field_x;
    const hand_y = field_y + card_h + pad_y;

    const enemy_deck = rl.Vector2{ .x = margin_x, .y = field_y };
    const player_deck = rl.Vector2{ .x = margin_x, .y = hand_y };
    const discard = rl.Vector2{ .x = Config.screen_width - card_w - margin_x, .y = hand_y };
    const removed = rl.Vector2{ .x = Config.screen_width - card_w - margin_x, .y = field_y };
};

const UI = struct {
    // Button Constants
    const btn_w = 100;
    const btn_h = 30;
    const btn_spacing = 20;
    const btn_row_y = Layout.hand_y + Layout.card_h + 30;

    const help_btn_w = 80;
    const help_btn_x = Config.screen_width - help_btn_w - Layout.margin_x;

    const fs_btn_w = 100;
    const fs_btn_h = 30;
    const fs_btn_x = Layout.margin_x;
    const fs_btn_y = btn_row_y;

    const sacrifice_btn_x = (Config.screen_width - (btn_w * 2 + btn_spacing)) / 2;
    const delay_btn_x = sacrifice_btn_x + btn_w + btn_spacing;
    const confirm_btn_x = (Config.screen_width - btn_w) / 2;
    const play_again_btn_w = btn_w + 20;
    const play_again_btn_x = (Config.screen_width - play_again_btn_w) / 2;

    // Tutorial Constants
    const tut_box_w = 500;
    const tut_box_h = 150;
    const tut_box_x = (Config.screen_width - tut_box_w) / 2;
    const tut_box_y_center = (Config.screen_height - tut_box_h) / 2;
    const tut_box_y_top = Layout.margin_y - 10;
    const tut_box_y_bottom = Layout.hand_y - 10;
    const tut_text_margin = 20;
    const tut_btn_w = 80;
    const tut_btn_h = 30;

    const hl_field_off = 10;
    const hl_field_w = (Layout.card_w + Layout.card_spacing) * 4 - Layout.card_spacing + hl_field_off * 2;
    const hl_field_h = Layout.card_h + hl_field_off * 2;

    const tut_config = .{
        .x = tut_box_x,
        .y_top = tut_box_y_top,
        .y_center = tut_box_y_center,
        .y_bottom = tut_box_y_bottom,
        .w = tut_box_w,
        .h = tut_box_h,
        .text_margin = tut_text_margin,
        .btn_w = tut_btn_w,
        .btn_h = tut_btn_h,
    };
};

const ActionType = enum { none, capture, sacrifice, delay, discard };

const tutorial_steps = [_]TutorialStep{
    .{ .text = "Welcome to CARD CAPTURE! Click Next to learn the basics." },
    .{
        .text = "This is the ENEMY DECK. It contains cards you must CAPTURE to WIN!",
        .highlight = .{ .x = Layout.enemy_deck.x - 5, .y = Layout.enemy_deck.y - 5, .width = Layout.card_w + 10, .height = Layout.card_h + 30 },
        .box_pos = .bottom,
    },
    .{
        .text = "This is the FIELD. Your goal is to CAPTURE or REMOVE these.",
        .highlight = .{ .x = Layout.field_x - UI.hl_field_off, .y = Layout.field_y - UI.hl_field_off, .width = UI.hl_field_w, .height = UI.hl_field_h },
        .box_pos = .bottom,
    },
    .{
        .text = "This is your HAND. You use these cards to interact with the field.",
        .highlight = .{ .x = Layout.hand_x - UI.hl_field_off, .y = Layout.hand_y - UI.hl_field_off, .width = UI.hl_field_w, .height = UI.hl_field_h },
        .box_pos = .top,
    },
    .{
        .text = "On your TURN, you may take ONE of three actions: CAPTURE, SACRIFICE, or DELAY.",
    },
    .{
        .text = "To CAPTURE: Select cards with the same SUIT in your HAND.",
        .highlight = .{ .x = Layout.hand_x - UI.hl_field_off, .y = Layout.hand_y - UI.hl_field_off, .width = UI.hl_field_w, .height = UI.hl_field_h },
        .box_pos = .top,
    },
    .{
        .text = "Then, select a card in the FIELD of equal or lesser VALUE to CAPTURE.",
        .highlight = .{ .x = Layout.field_x - UI.hl_field_off, .y = Layout.field_y - UI.hl_field_off, .width = UI.hl_field_w, .height = UI.hl_field_h },
        .box_pos = .bottom,
    },
    .{
        .text = "NOTE: Jokers MIMIC the highest VALUE card in your hand of the matching SUIT.",
    },
    .{
        .text = "The CAPTURED card and all cards used from your HAND are placed in your DISCARD pile.",
        .highlight = .{ .x = Layout.discard.x - 5, .y = Layout.discard.y - 5, .width = Layout.card_w + 10, .height = Layout.card_h + 30 },
        .box_pos = .top,
    },
    .{
        .text = "To SACRIFICE: Select ONE card from your hand. Both it and the rightmost field card are REMOVED forever.",
        .highlight = .{ .x = UI.sacrifice_btn_x - 5, .y = UI.btn_row_y - 5, .width = UI.btn_w + 10, .height = UI.btn_h + 10 },
        .box_pos = .top,
    },
    .{
        .text = "To DELAY: Select TWO cards from your hand to REMOVE, the rightmost field card goes to the bottom of the ENEMY DECK.",
        .highlight = .{ .x = UI.delay_btn_x - 5, .y = UI.btn_row_y - 5, .width = UI.btn_w + 10, .height = UI.btn_h + 10 },
        .box_pos = .top,
    },
    .{
        .text = "After your TURN, cards in the FIELD move to the RIGHT and a new card is drawn from the ENEMY DECK.",
        .highlight = .{ .x = Layout.field_x - UI.hl_field_off, .y = Layout.field_y - UI.hl_field_off, .width = UI.hl_field_w, .height = UI.hl_field_h },
        .box_pos = .bottom,
    },
    .{
        .text = "Then, you may DISCARD any number of cards from your HAND.",
        .highlight = .{ .x = Layout.hand_x - UI.hl_field_off, .y = Layout.hand_y - UI.hl_field_off, .width = UI.hl_field_w, .height = UI.hl_field_h },
        .box_pos = .top,
    },
    .{
        .text = "Finally, draw from your DECK until you have FOUR cards in your HAND before taking your next TURN.",
        .highlight = .{ .x = Layout.player_deck.x - 5, .y = Layout.player_deck.y - 5, .width = Layout.card_w + 10, .height = Layout.card_h + 30 },
        .box_pos = .top,
    },
    .{
        .text = "If your DECK is empty, SHUFFLE your DISCARD PILE. It becomes your new DECK.",
        .highlight = .{ .x = Layout.discard.x - 5, .y = Layout.discard.y - 5, .width = Layout.card_w + 10, .height = Layout.card_h + 30 },
        .box_pos = .top,
    },
    .{
        .text = "To WIN: Capture all FACE CARDS (A, J, Q, K)! If a FACE CARD is REMOVED, you LOSE...",
    },
};

// --- GLOBALS ---
var prng_instance: std.Random.DefaultPrng = undefined;
var global_state: GameState = undefined;
var card_texture: rl.Texture2D = undefined;
var game_font: rl.Font = undefined;
var is_initialized: bool = false;
var main_allocator: std.mem.Allocator = undefined;

// Selection State
var selected_hand: [4]bool = [_]bool{false} ** 4;
var selected_field: ?usize = null;
var hovered_hand: ?usize = null;

// Animation State
var field_visuals: [4]?VisualCard = [_]?VisualCard{null} ** 4;
var hand_visuals: [4]?VisualCard = [_]?VisualCard{null} ** 4;
var flying_visuals: [16]?VisualCard = [_]?VisualCard{null} ** 16;
var removed_count: usize = 0;

// Discard View State
// `discard_view_t` animates between 0 (all cards stacked in the pile) and 1 (spread out).
var discard_view_open: bool = false;
var discard_view_t: f32 = 0;

/// Brief side-to-side wiggle that signals an invalid action.
const Shake = struct {
    const duration = 0.35;
    const amplitude = 5;
    const frequency = 60;

    const Button = enum { sacrifice, delay };

    var time_left: f32 = 0;
    var hand: [4]bool = [_]bool{false} ** 4;
    var field: ?usize = null;
    var button: ?Button = null;

    /// Shakes the selected hand cards plus the given field card or button.
    fn trigger(field_idx: ?usize, btn: ?Button) void {
        time_left = duration;
        hand = selected_hand;
        field = field_idx;
        button = btn;
    }

    fn update(dt: f32) void {
        time_left = @max(0, time_left - dt);
    }

    fn offset() f32 {
        if (time_left <= 0) return 0;
        return amplitude * (time_left / duration) * @sin(time_left * frequency);
    }

    fn handOffset(i: usize) f32 {
        return if (hand[i]) offset() else 0;
    }

    fn fieldOffset(i: usize) f32 {
        return if (field == i) offset() else 0;
    }

    fn buttonOffset(btn: Button) i32 {
        return if (button == btn) @intFromFloat(offset()) else 0;
    }
};

/// Seconds since the game ended; drives the VICTORY / DEFEAT animation.
var game_over_t: f32 = 0;

// Tutorial State
var tut_state: TutorialState = .{ .steps = &tutorial_steps };

// --- FUNCTIONS ---

pub fn main() !void {
    main_allocator = if (builtin.os.tag == .emscripten)
        std.heap.wasm_allocator
    else
        std.heap.c_allocator;

    rl.initWindow(Config.screen_width, Config.screen_height, "Card Capture");

    var seed: u64 = undefined;
    try std.posix.getrandom(std.mem.asBytes(&seed));
    prng_instance = std.Random.DefaultPrng.init(seed);

    card_texture = try rl.loadTexture("assets/cards.png");
    rl.setTextureFilter(card_texture, .point);

    game_font = try rl.loadFont("assets/fonts/m6x11.ttf");

    try restartGame();

    if (builtin.os.tag == .emscripten) {
        rl.setTargetFPS(Config.target_fps);
        emscripten.emscripten_set_main_loop(updateDrawFrame, 0, 1);
    } else {
        defer rl.closeWindow();
        defer rl.unloadTexture(card_texture);
        defer rl.unloadFont(game_font);
        defer global_state.deinit();

        rl.setTargetFPS(Config.target_fps);
        while (!rl.windowShouldClose()) {
            updateDrawFrame();
        }
    }
}

fn restartGame() !void {
    if (is_initialized) {
        global_state.deinit();
    }

    global_state = try GameState.init(main_allocator, prng_instance.random());

    for (0..4) |i| selected_hand[i] = false;
    selected_field = null;

    for (0..4) |i| {
        field_visuals[i] = null;
        hand_visuals[i] = null;
    }
    for (0..16) |i| flying_visuals[i] = null;
    removed_count = 0;
    Shake.time_left = 0;
    game_over_t = 0;
    discard_view_open = false;
    discard_view_t = 0;
    Reshuffle.active = false;
    Reshuffle.pending_hand = [_]bool{false} ** 4;
    tut_state.active = false;
    tut_state.current_step = 0;

    syncVisuals(.none);
    is_initialized = true;
}

fn spawnFlying(card: Card, start: rl.Vector2, end: rl.Vector2) void {
    // Removed cards and cards returned to the enemy deck end up face-down.
    const face_down = std.meta.eql(end, Layout.removed) or std.meta.eql(end, Layout.enemy_deck);
    for (&flying_visuals) |*v| {
        if (v.* == null) {
            v.* = VisualCard{
                .card = card,
                .pos = start,
                .target_pos = end,
                .active = true,
                .flip = if (face_down) 0 else 1,
                .face_up = !face_down,
            };
            return;
        }
    }
}

fn handSlotX(i: usize) f32 {
    return @as(f32, @floatFromInt(Layout.hand_x + @as(i32, @intCast(i)) * (Layout.card_w + Layout.card_spacing)));
}

/// Where hand card `i` should rest: raised when selected, slightly raised when hovered.
fn handTarget(i: usize) rl.Vector2 {
    const lift: f32 = if (selected_hand[i]) Layout.select_lift else if (hovered_hand == i) Layout.hover_lift else 0;
    return .{ .x = handSlotX(i), .y = Layout.hand_y - lift };
}

/// Clickable area of hand slot `i`, extended upward to cover a raised card.
fn handRect(i: usize) rl.Rectangle {
    return .{ .x = handSlotX(i), .y = Layout.hand_y - Layout.select_lift, .width = Layout.card_w, .height = Layout.card_h + Layout.select_lift };
}

fn updateHandTargets() void {
    hovered_hand = null;
    const interactive = global_state.phase != .game_over and !Reshuffle.active and discard_view_t == 0 and !tut_state.active;
    if (interactive) {
        const mouse = rl.getMousePosition();
        for (0..4) |i| {
            if (global_state.hand[i] != null and rl.checkCollisionPointRec(mouse, handRect(i))) hovered_hand = i;
        }
    }

    for (&hand_visuals, 0..) |*maybe_v, i| if (maybe_v.*) |*v| {
        v.target_pos = handTarget(i);
    };
}

/// Number of flying cards still headed to `target`; piles hide them until they land.
fn inFlightTo(target: rl.Vector2) usize {
    var count: usize = 0;
    for (flying_visuals) |maybe_v| if (maybe_v) |v| {
        if (v.target_pos.x == target.x and v.target_pos.y == target.y) count += 1;
    };
    return count;
}

fn syncVisuals(action: ActionType) void {
    // 1. Process Hand
    var old_hand = hand_visuals;
    var hand_deals: f32 = 0;
    for (0..4) |i| {
        const target = handTarget(i);

        if (global_state.hand[i]) |card| {
            var found_prev = false;
            for (0..4) |prev_i| {
                if (old_hand[prev_i]) |prev_v| {
                    if (std.meta.eql(prev_v.card, card)) {
                        hand_visuals[i] = prev_v;
                        hand_visuals[i].?.target_pos = target;
                        old_hand[prev_i] = null;
                        found_prev = true;
                        break;
                    }
                }
            }
            if (!found_prev) {
                hand_visuals[i] = VisualCard{ .card = card, .pos = Layout.player_deck, .target_pos = target, .active = true, .flip = 0, .flip_speed = Layout.hand_flip_speed, .delay = hand_deals * Layout.hand_deal_stagger };
                hand_deals += 1;
            }
        } else {
            hand_visuals[i] = null;
        }
    }

    for (old_hand) |maybe_v| {
        if (maybe_v) |v| {
            const end_pos = if (action == .sacrifice or action == .delay) Layout.removed else Layout.discard;
            spawnFlying(v.card, v.pos, end_pos);
        }
    }

    // 2. Process Field
    var old_field = field_visuals;
    // A delayed card always travels to the enemy deck first, even when it is drawn right
    // back out (empty enemy deck), so every field card enters from the deck on the left.
    var delayed: ?VisualCard = null;
    if (action == .delay) {
        delayed = old_field[0];
        old_field[0] = null;
    }
    const deal_start: f32 = if (delayed != null) Layout.delay_return_time else 0;
    var field_deals: f32 = 0;
    for (0..4) |i| {
        const x = @as(f32, @floatFromInt(Layout.field_x + @as(i32, @intCast(3 - i)) * (Layout.card_w + Layout.card_spacing)));
        const target = rl.Vector2{ .x = x, .y = Layout.field_y };

        if (global_state.field[i]) |card| {
            var found_prev = false;
            for (0..4) |prev_i| {
                if (old_field[prev_i]) |prev_v| {
                    if (std.meta.eql(prev_v.card, card)) {
                        field_visuals[i] = prev_v;
                        field_visuals[i].?.target_pos = target;
                        old_field[prev_i] = null;
                        found_prev = true;
                        break;
                    }
                }
            }
            if (!found_prev) {
                field_visuals[i] = VisualCard{ .card = card, .pos = Layout.enemy_deck, .target_pos = target, .active = true, .flip = 0, .delay = deal_start + field_deals * Layout.deal_stagger };
                field_deals += 1;
            }
        } else {
            field_visuals[i] = null;
        }
    }

    for (old_field) |maybe_v| {
        if (maybe_v) |v| {
            var end_pos = Layout.discard;
            if (action == .delay) {
                end_pos = Layout.enemy_deck;
            } else if (action == .sacrifice) {
                end_pos = Layout.removed;
            }
            spawnFlying(v.card, v.pos, end_pos);
        }
    }
    if (delayed) |v| spawnFlying(v.card, v.pos, Layout.enemy_deck);
}

fn processInput() void {
    if (!is_initialized) return;

    if (rl.isMouseButtonPressed(.left)) {
        const mouse = rl.getMousePosition();

        if (tut_state.handleInput(mouse, UI.tut_config)) {
            return;
        }

        // Block input while the reshuffle animation plays.
        if (Reshuffle.active) return;

        // Discard View: while open (or still animating), any click sends the cards back.
        if (discard_view_open or discard_view_t > 0) {
            discard_view_open = false;
            return;
        }
        const discard_rect = rl.Rectangle{ .x = Layout.discard.x, .y = Layout.discard.y, .width = Layout.card_w, .height = Layout.card_h };
        if (global_state.discard_pile.count() > 0 and rl.checkCollisionPointRec(mouse, discard_rect)) {
            discard_view_open = true;
            return;
        }

        // Global Buttons
        if (rl.checkCollisionPointRec(mouse, .{ .x = UI.fs_btn_x, .y = UI.fs_btn_y, .width = UI.fs_btn_w, .height = UI.fs_btn_h })) {
            rl.toggleFullscreen();
            return;
        }
        if (rl.checkCollisionPointRec(mouse, .{ .x = UI.help_btn_x, .y = UI.btn_row_y, .width = UI.help_btn_w, .height = UI.btn_h })) {
            tut_state.active = true;
            tut_state.current_step = 0;
            return;
        }

        if (global_state.phase == .game_over) {
            if (rl.checkCollisionPointRec(mouse, .{ .x = UI.play_again_btn_x, .y = UI.btn_row_y, .width = UI.play_again_btn_w, .height = UI.btn_h })) {
                restartGame() catch {};
            }
            return;
        }

        // 1. Hand Clicks
        for (0..4) |i| {
            if (rl.checkCollisionPointRec(mouse, handRect(i))) {
                if (global_state.hand[i] != null) {
                    selected_hand[i] = !selected_hand[i];
                }
            }
        }

        // 2. Field Clicks
        for (0..4) |i| {
            const x = @as(f32, @floatFromInt(Layout.field_x + @as(i32, @intCast(3 - i)) * (Layout.card_w + Layout.card_spacing)));
            const rect = rl.Rectangle{ .x = x, .y = Layout.field_y, .width = Layout.card_w, .height = Layout.card_h };
            if (rl.checkCollisionPointRec(mouse, rect)) {
                if (global_state.field[i]) |_| {
                    var h_indices: [4]usize = undefined;
                    var count: usize = 0;
                    for (selected_hand, 0..) |sel, j| if (sel) {
                        h_indices[count] = j;
                        count += 1;
                    };

                    if (count > 0 and global_state.phase == .action) {
                        if (global_state.playCapture(h_indices[0..count], i, null)) |success| {
                            if (success) {
                                resetSelection();
                                syncVisuals(.capture);
                                return;
                            }
                        } else |_| {}
                        Shake.trigger(i, null);
                    }
                    selected_field = if (selected_field == i) null else i;
                }
            }
        }

        // 3. Action Buttons
        if (global_state.phase == .action) {
            if (rl.checkCollisionPointRec(mouse, .{ .x = UI.sacrifice_btn_x, .y = UI.btn_row_y, .width = UI.btn_w, .height = UI.btn_h })) {
                handleSacrifice();
            }
            if (rl.checkCollisionPointRec(mouse, .{ .x = UI.delay_btn_x, .y = UI.btn_row_y, .width = UI.btn_w, .height = UI.btn_h })) {
                handleDelay();
            }
        } else if (global_state.phase == .discard) {
            if (rl.checkCollisionPointRec(mouse, .{ .x = UI.confirm_btn_x, .y = UI.btn_row_y, .width = UI.btn_w, .height = UI.btn_h })) {
                handleDiscard();
            }
        }
    }

    if (tut_state.active) {
        if (rl.isKeyPressed(.right)) {
            tut_state.current_step += 1;
            if (tut_state.current_step >= tutorial_steps.len) {
                tut_state.active = false;
                tut_state.current_step = 0;
            }
        }
        if (tut_state.current_step > 0 and rl.isKeyPressed(.left)) {
            tut_state.current_step -= 1;
        }
        if (rl.isKeyPressed(.escape)) {
            tut_state.active = false;
            tut_state.current_step = 0;
        }
    }
}

fn handleSacrifice() void {
    var count: usize = 0;
    var last_idx: usize = 0;
    for (selected_hand, 0..) |sel, i| if (sel) {
        count += 1;
        last_idx = i;
    };

    if (count == 1 and global_state.playSacrifice(last_idx)) {
        removed_count += 2;
        resetSelection();
        syncVisuals(.sacrifice);
        return;
    }
    Shake.trigger(null, .sacrifice);
}

fn handleDelay() void {
    var h_indices: [2]usize = undefined;
    var count: usize = 0;
    for (selected_hand, 0..) |sel, i| if (sel and count < 2) {
        h_indices[count] = i;
        count += 1;
    };

    if (count == 2) {
        if (global_state.playDelay(h_indices)) |success| {
            if (success) {
                removed_count += 2;
                resetSelection();
                syncVisuals(.delay);
                return;
            }
        } else |_| {}
    }
    Shake.trigger(null, .delay);
}

fn handleDiscard() void {
    var h_indices: [4]usize = undefined;
    var count: usize = 0;
    for (selected_hand, 0..) |sel, i| if (sel) {
        h_indices[count] = i;
        count += 1;
    };

    // Snapshot what the discard pile will hold once these cards are discarded, so a
    // reshuffle can be animated afterwards (the rules move it into the deck instantly).
    var pile: [54]Card = undefined;
    var pile_n = global_state.discard_pile.count();
    const pre_n = pile_n;
    @memcpy(pile[0..pile_n], global_state.discard_pile.cards[0..pile_n]);
    var empty_slots: [4]bool = undefined;
    for (0..4) |i| {
        empty_slots[i] = global_state.hand[i] == null or selected_hand[i];
        if (selected_hand[i]) if (global_state.hand[i]) |c| {
            pile[pile_n] = c;
            pile_n += 1;
        };
    }
    const pre_deck = global_state.deck.count();

    global_state.playDiscard(h_indices[0..count]) catch {
        return;
    };
    resetSelection();
    syncVisuals(.discard);

    // The discard pile only empties when it is shuffled back into the deck.
    if (pile_n > 0 and global_state.discard_pile.count() == 0) {
        Reshuffle.start(pile[0..pile_n], pre_n, empty_slots, pre_deck);
    }
}

/// Animates the discard pile being gathered into the empty deck and shuffled,
/// then deals out the hand cards that were drawn from the new deck.
const Reshuffle = struct {
    const wait_time = 0.45; // let this turn's discards land on the pile first
    const flight_time = 0.4;
    const max_stagger = 0.06;
    const max_gather_spread = 0.6;
    const shuffle_time = 0.9;
    const riffles = 3;
    const arc_height = 45;
    const split_dx = 22;
    const split_dy = 10;
    const split_rot = 10;
    const layers = 4;

    var active: bool = false;
    var t: f32 = 0;
    var cards: [54]Card = undefined;
    var n: usize = 0;
    var pre_n: usize = 0; // cards in the pile before this turn's discards
    var pending_hand: [4]bool = [_]bool{false} ** 4;

    fn start(pile: []const Card, pile_pre_n: usize, empty_slots: [4]bool, pre_deck: usize) void {
        @memcpy(cards[0..pile.len], pile);
        n = pile.len;
        pre_n = pile_pre_n;
        t = 0;
        active = true;

        // Hand slots are refilled in index order: the first `pre_deck` came from the old
        // deck and deal immediately; the rest wait until the shuffle finishes.
        var from_old_deck = pre_deck;
        for (0..4) |i| {
            pending_hand[i] = false;
            if (!empty_slots[i]) continue;
            if (from_old_deck > 0) {
                from_old_deck -= 1;
                continue;
            }
            if (hand_visuals[i]) |*v| {
                v.pos = Layout.player_deck;
                v.active = false;
                pending_hand[i] = true;
            }
        }
    }

    fn stagger() f32 {
        return @min(max_stagger, max_gather_spread / @as(f32, @floatFromInt(@max(n, 1))));
    }

    fn gatherEnd() f32 {
        return wait_time + stagger() * @as(f32, @floatFromInt(n - 1)) + flight_time;
    }

    /// Flight progress of the k-th card to leave the pile (k = 0 is the top card).
    fn progress(k: usize) f32 {
        const start_t = wait_time + stagger() * @as(f32, @floatFromInt(k));
        return std.math.clamp((t - start_t) / flight_time, 0, 1);
    }

    fn countSince(offset: f32) usize {
        if (t < offset) return 0;
        return @min(n, @as(usize, @intFromFloat((t - offset) / stagger())) + 1);
    }

    fn departed() usize {
        return countSince(wait_time);
    }

    fn landed() usize {
        return countSince(wait_time + flight_time);
    }

    fn update(dt: f32) void {
        if (!active) return;
        t += dt;
        if (t >= gatherEnd() + shuffle_time) {
            active = false;
            for (&pending_hand, 0..) |*p, i| {
                if (p.*) if (hand_visuals[i]) |*v| {
                    v.active = true;
                };
                p.* = false;
            }
        }
    }

    fn drawDiscardPile(label_size: f32) void {
        const remaining = if (t < wait_time) pre_n else n - departed();
        if (remaining > 0) {
            const top = cards[remaining - 1];
            (VisualCard{ .card = top, .pos = Layout.discard, .target_pos = Layout.discard }).draw(card_texture, Layout.card_w, Layout.card_h);
        } else gui_card.drawSlot(Layout.discard, Layout.card_w, Layout.card_h, .gray);
        gui_ui.drawLabel(game_font, "Discard: {d}", remaining, Layout.discard, label_size, .light_gray, Layout.card_h);
    }

    fn drawDeck(label_size: f32) void {
        const end = gatherEnd();
        const in_deck = if (t >= end) n else landed();
        if (t >= end) {
            drawRiffle((t - end) / shuffle_time);
        } else if (in_deck > 0) {
            gui_card.drawCardBack(card_texture, Layout.player_deck, Layout.card_w, Layout.card_h);
        } else gui_card.drawSlot(Layout.player_deck, Layout.card_w, Layout.card_h, .gray);
        gui_ui.drawLabel(game_font, "Deck: {d}", in_deck, Layout.player_deck, label_size, .light_gray, Layout.card_h);
    }

    /// Draws the deck split into two halves that repeatedly pull apart and riffle back together.
    fn drawRiffle(u: f32) void {
        const cycle = u * riffles;
        const c = cycle - @floor(cycle);
        const s = @sin(std.math.pi * c);
        const cx = Layout.player_deck.x + Layout.card_w / 2.0;
        const cy = Layout.player_deck.y + Layout.card_h / 2.0;

        // Alternate which half is on top as the halves come back together, like interleaving.
        const left_first = c >= 0.5;
        for (0..2) |pass| {
            const left = (pass == 0) == left_first;
            const sign: f32 = if (left) -1 else 1;
            for (0..layers) |layer| {
                const lift = @as(f32, @floatFromInt(layer)) * 1.5 * s;
                drawBackRotated(
                    cx + sign * split_dx * s,
                    cy - split_dy * s - lift,
                    sign * split_rot * s,
                );
            }
        }

        // "SHUFFLE!" pops up above the deck.
        const alpha = @sin(std.math.pi * u);
        const size: f32 = 16 + 4 * alpha;
        const text = "SHUFFLE!";
        const tw = rl.measureTextEx(game_font, text, size, 1).x;
        rl.drawTextEx(game_font, text, .{ .x = cx - tw / 2, .y = Layout.player_deck.y - 6 - size }, size, 1, rl.fade(.gold, alpha));
    }

    fn drawBackRotated(cx: f32, cy: f32, rotation: f32) void {
        const sw = @as(f32, @floatFromInt(card_texture.width)) / gui_card.Anim.sheet_cols;
        const sh = @as(f32, @floatFromInt(card_texture.height)) / gui_card.Anim.sheet_rows;
        rl.drawTexturePro(
            card_texture,
            .{ .x = 0, .y = 0, .width = sw, .height = sh },
            .{ .x = cx, .y = cy, .width = Layout.card_w, .height = Layout.card_h },
            .{ .x = Layout.card_w / 2.0, .y = Layout.card_h / 2.0 },
            rotation,
            .white,
        );
    }

    /// Draws cards in flight from the discard pile to the deck, flipping face-down on the way.
    fn drawFlying() void {
        for (0..n) |k| {
            const p = progress(k);
            if (p <= 0 or p >= 1) continue;
            const e = p * p * (3 - 2 * p); // smoothstep
            const flip = @cos(std.math.pi * e);
            const w = Layout.card_w * @abs(flip);
            const pos = rl.Vector2{
                .x = Layout.discard.x + (Layout.player_deck.x - Layout.discard.x) * e + (Layout.card_w - w) / 2,
                .y = Layout.discard.y + (Layout.player_deck.y - Layout.discard.y) * e - arc_height * @sin(std.math.pi * e),
            };
            if (flip > 0) {
                (VisualCard{ .card = cards[n - 1 - k], .pos = pos, .target_pos = pos }).draw(card_texture, w, Layout.card_h);
            } else {
                gui_card.drawCardBack(card_texture, pos, w, Layout.card_h);
            }
        }
    }
};

const DiscardView = struct {
    const speed = 2.5; // full open/close transitions per second
    const stagger = 0.5; // fraction of the transition spent staggering cards
    const area_x = Layout.margin_x;
    const area_y = 15;
    const area_w = Config.screen_width - 2 * Layout.margin_x;
    const area_h = UI.btn_row_y - 5 - area_y;
    const gap = 6;
    const scales = [_]f32{ 1.0, 0.8, 0.65, 0.55, 0.45, 0.35 };

    const Grid = struct { w: f32, h: f32, cols: usize, x0: f32, y0: f32 };

    /// Picks the largest card scale at which `n` cards fit in the view area.
    fn grid(n: usize) Grid {
        var g: Grid = undefined;
        for (scales) |s| {
            const w = Layout.card_w * s;
            const h = Layout.card_h * s;
            const cols: usize = @max(1, @as(usize, @intFromFloat((area_w + gap) / (w + gap))));
            const rows = (n + cols - 1) / cols;
            const used_cols = @min(cols, n);
            const grid_w = @as(f32, @floatFromInt(used_cols)) * (w + gap) - gap;
            const grid_h = @as(f32, @floatFromInt(rows)) * (h + gap) - gap;
            g = .{ .w = w, .h = h, .cols = cols, .x0 = area_x + (area_w - grid_w) / 2, .y0 = area_y + (area_h - grid_h) / 2 };
            if (grid_h <= area_h) break;
        }
        return g;
    }

    fn update(dt: f32) void {
        const dir: f32 = if (discard_view_open) 1 else -1;
        discard_view_t = std.math.clamp(discard_view_t + dir * dt * speed, 0, 1);
    }

    fn draw() void {
        const n = global_state.discard_pile.count();
        if (discard_view_t <= 0 or n == 0) return;

        const t = discard_view_t;
        rl.drawRectangle(0, 0, Config.screen_width, Config.screen_height, rl.fade(.black, 0.7 * t));

        const g = grid(n);
        const last: f32 = @floatFromInt(@max(n, 2) - 1);
        for (global_state.discard_pile.cards[0..n], 0..) |card, i| {
            // The top of the pile moves first when opening and settles last when closing.
            const delay = @as(f32, @floatFromInt(n - 1 - i)) / last * stagger;
            const p = std.math.clamp((t - delay) / (1 - stagger), 0, 1);
            const e = p * p * (3 - 2 * p); // smoothstep

            const col: f32 = @floatFromInt(i % g.cols);
            const row: f32 = @floatFromInt(i / g.cols);
            const gx = g.x0 + col * (g.w + gap);
            const gy = g.y0 + row * (g.h + gap);

            const pos = rl.Vector2{
                .x = Layout.discard.x + (gx - Layout.discard.x) * e,
                .y = Layout.discard.y + (gy - Layout.discard.y) * e,
            };
            const w = Layout.card_w + (g.w - Layout.card_w) * e;
            const h = Layout.card_h + (g.h - Layout.card_h) * e;
            (VisualCard{ .card = card, .pos = pos, .target_pos = pos }).draw(card_texture, w, h);
        }

        var buf: [64]u8 = undefined;
        const text = std.fmt.bufPrintZ(&buf, "DISCARD PILE ({d}) - click to return", .{n}) catch "DISCARD PILE";
        const size = 16;
        const tw = rl.measureTextEx(game_font, text, size, 1).x;
        rl.drawTextEx(game_font, text, .{ .x = (Config.screen_width - tw) / 2, .y = UI.btn_row_y + (UI.btn_h - size) / 2 }, size, 1, rl.fade(.ray_white, t));
    }
};

/// Fills `buf` with the indices of the selected hand cards and returns them.
fn selectedHandIndices(buf: *[4]usize) []usize {
    var count: usize = 0;
    for (selected_hand, 0..) |sel, i| if (sel) {
        buf[count] = i;
        count += 1;
    };
    return buf[0..count];
}

/// Pulsing outline around field cards that the current hand selection can capture.
fn drawCapturableGlow() void {
    if (global_state.phase != .action) return;
    var buf: [4]usize = undefined;
    const indices = selectedHandIndices(&buf);
    if (indices.len == 0) return;

    const pulse: f32 = @floatCast(0.5 + 0.5 * @sin(rl.getTime() * 6));
    for (field_visuals, 0..) |maybe_v, i| if (maybe_v) |v| {
        if (!global_state.canCapture(indices, i, null)) continue;
        const pad = 2 + 2 * pulse;
        rl.drawRectangleLinesEx(.{ .x = v.pos.x - pad, .y = v.pos.y - pad, .width = Layout.card_w + 2 * pad, .height = Layout.card_h + 2 * pad }, 3, rl.fade(.gold, 0.4 + 0.6 * pulse));
    };
}

fn drawGameOver() void {
    const t = game_over_t;
    const won = global_state.is_won;
    const appear = std.math.clamp(t / 0.5, 0, 1);
    const center = rl.Vector2{
        .x = Config.screen_width / 2.0,
        .y = Layout.margin_y + (Layout.hand_y + Layout.card_h - Layout.margin_y) / 2.0,
    };

    // On a loss the title moves up to make room for the reason underneath.
    const reason_size = 14;
    const has_reason = !won and global_state.loss_reason != null;
    const title_y = if (has_reason) center.y - 10 else center.y;

    // Dim band behind the message.
    const band_h: f32 = if (has_reason) 84 else 70;
    rl.drawRectangleRec(.{ .x = 0, .y = center.y - band_h / 2.0, .width = Config.screen_width, .height = band_h }, rl.fade(.black, 0.6 * appear));

    // Victory: gold sparkles orbiting the message.
    if (won) {
        const sparkles = 14;
        for (0..sparkles) |k| {
            const kf: f32 = @floatFromInt(k);
            const angle = kf / sparkles * 2 * std.math.pi + t * 0.8;
            const pos = rl.Vector2{
                .x = center.x + @cos(angle) * (110 + 10 * @sin(t * 2 + kf)),
                .y = center.y + @sin(angle) * (30 + 5 * @sin(t * 3 + kf)),
            };
            const twinkle = 0.5 + 0.5 * @sin(t * 6 + kf * 1.7);
            rl.drawPoly(pos, 4, (2 + 3 * twinkle) * appear, t * 90 + kf * 20, rl.fade(.gold, twinkle * appear));
        }
    }

    // Pop the text in with an overshoot (easeOutBack).
    const c1 = 1.70158;
    const x = appear - 1;
    const pop = 1 + (c1 + 1) * x * x * x + c1 * x * x;
    const size = 32 * pop;
    if (size < 1) return;

    // Defeat: the message shakes and settles.
    const shake = if (won) 0 else 8 * @exp(-4 * t) * @sin(t * 45);

    const msg = if (won) "VICTORY!" else "DEFEAT";
    const col = if (won) rl.Color.gold else rl.Color.red;
    const tw = rl.measureTextEx(game_font, msg, size, 1).x;
    rl.drawTextEx(game_font, msg, .{ .x = center.x - tw / 2 + shake, .y = title_y - size / 2 }, size, 1, rl.fade(col, std.math.clamp(t / 0.25, 0, 1)));

    // Loss reason fades in once the title has landed.
    if (has_reason) {
        var buf: [96]u8 = undefined;
        const text = global_state.loss_reason.?.describe(&buf);
        var zbuf: [97:0]u8 = undefined;
        const ztext = std.fmt.bufPrintZ(&zbuf, "{s}", .{text}) catch "You lost.";
        const rw = rl.measureTextEx(game_font, ztext, reason_size, 1).x;
        const reason_alpha = std.math.clamp((t - 0.35) / 0.3, 0, 1);
        rl.drawTextEx(game_font, ztext, .{ .x = center.x - rw / 2, .y = title_y + 18 }, reason_size, 1, rl.fade(.light_gray, reason_alpha));
    }
}

fn resetSelection() void {
    for (0..4) |i| selected_hand[i] = false;
    selected_field = null;
}

export fn updateDrawFrame() void {
    // Limit the time step so a slow frame (e.g. the first one after loading) doesn't skip animations.
    const dt = @min(rl.getFrameTime(), 1.0 / 30.0);
    processInput();
    updateHandTargets();

    for (&field_visuals) |*maybe_v| if (maybe_v.*) |*v| v.update(dt);
    for (&hand_visuals) |*maybe_v| if (maybe_v.*) |*v| v.update(dt);
    for (&flying_visuals) |*maybe_v| {
        if (maybe_v.*) |*v| {
            v.update(dt);
            if (v.isAtTarget()) maybe_v.* = null;
        }
    }
    DiscardView.update(dt);
    Reshuffle.update(dt);
    Shake.update(dt);
    game_over_t = if (global_state.phase == .game_over) game_over_t + dt else 0;

    rl.beginDrawing();
    defer rl.endDrawing();

    rl.clearBackground(.dark_green);

    if (!is_initialized) {
        rl.drawTextEx(game_font, "Initializing...", .{ .x = 10, .y = 10 }, 20, 1, .red);
        return;
    }

    // Slots
    for (0..4) |i| gui_card.drawSlot(.{ .x = Layout.field_x + @as(f32, @floatFromInt(@as(i32, @intCast(3 - i)) * (Layout.card_w + Layout.card_spacing))), .y = Layout.field_y }, Layout.card_w, Layout.card_h, .gray);
    for (0..4) |i| gui_card.drawSlot(.{ .x = Layout.hand_x + @as(f32, @floatFromInt(@as(i32, @intCast(i)) * (Layout.card_w + Layout.card_spacing))), .y = Layout.hand_y }, Layout.card_w, Layout.card_h, .gray);

    // Cards
    drawCapturableGlow();
    for (field_visuals, 0..) |maybe_v, i| if (maybe_v) |field_v| {
        var v = field_v;
        v.pos.x += Shake.fieldOffset(i);
        v.draw(card_texture, Layout.card_w, Layout.card_h);
        if (selected_field == i) rl.drawRectangleLinesEx(.{ .x = v.pos.x, .y = v.pos.y, .width = Layout.card_w, .height = Layout.card_h }, 3, .yellow);
    };
    for (hand_visuals, 0..) |maybe_v, i| if (maybe_v) |hand_v| {
        if (Reshuffle.pending_hand[i]) continue;
        var v = hand_v;
        v.pos.x += Shake.handOffset(i);
        v.draw(card_texture, Layout.card_w, Layout.card_h);
        if (selected_hand[i]) rl.drawRectangleLinesEx(.{ .x = v.pos.x, .y = v.pos.y, .width = Layout.card_w, .height = Layout.card_h }, 3, .yellow);
    };

    // Decks & Piles (counts exclude cards still flying toward them)
    const label_size = 14;
    const enemy_shown = global_state.enemy_deck.count() -| inFlightTo(Layout.enemy_deck);
    if (enemy_shown > 0) {
        gui_card.drawCardBack(card_texture, Layout.enemy_deck, Layout.card_w, Layout.card_h);
    } else gui_card.drawSlot(Layout.enemy_deck, Layout.card_w, Layout.card_h, .gray);
    gui_ui.drawLabel(game_font, "Enemy: {d}", enemy_shown, Layout.enemy_deck, label_size, .light_gray, Layout.card_h);

    if (Reshuffle.active) {
        Reshuffle.drawDeck(label_size);
        Reshuffle.drawDiscardPile(label_size);
    } else {
        if (global_state.deck.count() > 0) {
            gui_card.drawCardBack(card_texture, Layout.player_deck, Layout.card_w, Layout.card_h);
        } else gui_card.drawSlot(Layout.player_deck, Layout.card_w, Layout.card_h, .gray);
        gui_ui.drawLabel(game_font, "Deck: {d}", global_state.deck.count(), Layout.player_deck, label_size, .light_gray, Layout.card_h);

        // Cards just discarded are the last ones appended, so show the pile beneath them.
        const discard_shown = global_state.discard_pile.count() -| inFlightTo(Layout.discard);
        if (discard_shown > 0 and discard_view_t == 0) {
            const top = global_state.discard_pile.cards[discard_shown - 1];
            (VisualCard{ .card = top, .pos = Layout.discard, .target_pos = Layout.discard }).draw(card_texture, Layout.card_w, Layout.card_h);
        } else gui_card.drawSlot(Layout.discard, Layout.card_w, Layout.card_h, .gray);
        gui_ui.drawLabel(game_font, "Discard: {d}", discard_shown, Layout.discard, label_size, .light_gray, Layout.card_h);
    }

    const removed_shown = removed_count -| inFlightTo(Layout.removed);
    if (removed_shown > 0) gui_card.drawCardBack(card_texture, Layout.removed, Layout.card_w, Layout.card_h) else gui_card.drawSlot(Layout.removed, Layout.card_w, Layout.card_h, .gray);
    gui_ui.drawLabel(game_font, "Removed", null, Layout.removed, label_size, .light_gray, Layout.card_h);

    // Cards moving between areas fly above the piles they land on.
    for (flying_visuals) |maybe_v| if (maybe_v) |v| v.draw(card_texture, Layout.card_w, Layout.card_h);

    // Reshuffle cards fly above the board, between the piles.
    if (Reshuffle.active) Reshuffle.drawFlying();

    // UI
    const buttons_live = !Reshuffle.active and discard_view_t == 0 and !tut_state.active;
    if (global_state.phase == .action) {
        gui_ui.drawButtonInteractive(game_font, UI.sacrifice_btn_x + Shake.buttonOffset(.sacrifice), UI.btn_row_y, UI.btn_w, UI.btn_h, "SACRIFICE", .orange, buttons_live);
        gui_ui.drawButtonInteractive(game_font, UI.delay_btn_x + Shake.buttonOffset(.delay), UI.btn_row_y, UI.btn_w, UI.btn_h, "DELAY", .dark_blue, buttons_live);
    } else if (global_state.phase == .discard) {
        gui_ui.drawButtonInteractive(game_font, UI.confirm_btn_x, UI.btn_row_y, UI.btn_w, UI.btn_h, "CONFIRM", .dark_gray, buttons_live);
    } else if (global_state.phase == .game_over) {
        drawGameOver();
        gui_ui.drawButtonInteractive(game_font, UI.play_again_btn_x, UI.btn_row_y, UI.play_again_btn_w, UI.btn_h, "PLAY AGAIN?", .dark_gray, buttons_live);
    }

    gui_ui.drawButtonInteractive(game_font, UI.help_btn_x, UI.btn_row_y, UI.help_btn_w, UI.btn_h, "HELP", .dark_gray, buttons_live);
    gui_ui.drawButtonInteractive(game_font, UI.fs_btn_x, UI.fs_btn_y, UI.fs_btn_w, UI.fs_btn_h, "FULLSCREEN", .dark_gray, buttons_live);

    DiscardView.draw();

    // Tutorial Overlay
    if (tut_state.active) {
        tut_state.draw(game_font, Config.screen_width, Config.screen_height, UI.tut_config);
    }
}
