const std = @import("std");
const card_mod = @import("card.zig");
const Card = card_mod.Card;
const Deck = card_mod.Deck;

// Game rules for "Card Capture".
// Card Capture is a deck-building solitaire game where the player 'purchases'
// cards from the enemy queue. If they aren't able to purchase a card, they
// must sacrifice card(s). But watch out! If the enemy ever takes a face card,
// you lose!

pub const Phase = enum {
    action,
    discard,
    game_over,
};

/// Why a game of Card Capture was lost.
pub const LossReason = union(enum) {
    /// A face card was removed by SACRIFICE.
    sacrificed: Card,
    /// A face card in the hand was removed by DELAY.
    delayed: Card,
    /// Hand, deck and discard pile are all empty.
    out_of_cards,
    /// The player has no cards left of this face card's suit, so it can never be captured.
    suit_exhausted: Card,

    /// Writes a short, player-facing explanation into `buf`.
    pub fn describe(self: LossReason, buf: []u8) []const u8 {
        return switch (self) {
            .sacrificed => |c| std.fmt.bufPrint(buf, "You sacrificed the {s} of {s}.", .{ rankName(c.rank), suitName(c.suit) }),
            .delayed => |c| std.fmt.bufPrint(buf, "DELAY removed the {s} of {s} from your hand.", .{ rankName(c.rank), suitName(c.suit) }),
            .out_of_cards => std.fmt.bufPrint(buf, "You ran out of cards to play.", .{}),
            .suit_exhausted => |c| std.fmt.bufPrint(buf, "You have no {s} left to capture the {s} of {s}.", .{ suitName(c.suit), rankName(c.rank), suitName(c.suit) }),
        } catch "You lost.";
    }

    fn rankName(r: card_mod.Rank) []const u8 {
        return switch (r) {
            .joker => "Joker",
            .ace => "Ace",
            .two => "2",
            .three => "3",
            .four => "4",
            .five => "5",
            .six => "6",
            .seven => "7",
            .eight => "8",
            .nine => "9",
            .ten => "10",
            .jack => "Jack",
            .queen => "Queen",
            .king => "King",
        };
    }

    fn suitName(s: card_mod.Suit) []const u8 {
        return switch (s) {
            .hearts => "Hearts",
            .diamonds => "Diamonds",
            .clubs => "Clubs",
            .spades => "Spades",
        };
    }
};

pub const GameState = struct {
    deck: Deck, // Player's deck
    enemy_deck: Deck,
    discard_pile: Deck,
    field: [4]?Card,
    hand: [4]?Card,
    captured_count: u32,
    allocator: std.mem.Allocator,
    is_lost: bool = false,
    is_won: bool = false,
    loss_reason: ?LossReason = null,
    phase: Phase = .action,

    /// Marks the game lost, keeping the first reason recorded.
    fn lose(self: *GameState, reason: LossReason) void {
        self.is_lost = true;
        if (self.loss_reason == null) self.loss_reason = reason;
    }

    pub fn emptyHand(self: GameState) bool {
        for (self.hand) |maybe_card| {
            if (maybe_card != null) return false;
        }
        return true;
    }

    fn isFaceCard(c: Card) bool {
        return switch (c.rank) {
            .ace, .jack, .queen, .king => true,
            else => false,
        };
    }

    pub fn init(allocator: std.mem.Allocator, rng: std.Random) !GameState {
        var player_deck = Deck.init(allocator, rng);
        var enemy_deck = Deck.init(allocator, rng);

        // Populate decks based on rules:
        // Player: 2-4 of each suit + 2 jokers
        // Enemy: everything else
        for (std.enums.values(card_mod.Suit)) |suit| {
            for (std.enums.values(card_mod.Rank)) |rank| {
                if (rank == .joker) continue; // Handle jokers separately

                const c = Card{ .suit = suit, .rank = rank };
                const rank_int = @intFromEnum(rank);
                if (rank_int >= 2 and rank_int <= 4) {
                    try player_deck.append(c);
                } else {
                    try enemy_deck.append(c);
                }
            }
        }

        // Add 2 jokers to player deck
        try player_deck.append(.{ .suit = .hearts, .rank = .joker });
        try player_deck.append(.{ .suit = .spades, .rank = .joker });

        enemy_deck.shuffle();
        player_deck.shuffle();

        var state = GameState{
            .deck = player_deck,
            .enemy_deck = enemy_deck,
            .discard_pile = Deck.init(allocator, rng),
            .field = .{ null, null, null, null },
            .hand = .{ null, null, null, null },
            .captured_count = 0,
            .allocator = allocator,
        };

        // Initial deal to field (4 cards from ENEMY deck)
        var dealt: usize = 0;
        while (dealt < 4) {
            if (state.enemy_deck.draw()) |c| {
                const rank_int = @intFromEnum(c.rank);
                if (rank_int == 1 or rank_int >= 11) {
                    try state.enemy_deck.putOnBottom(c);
                } else {
                    var i: usize = 0;
                    while (i < 4) : (i += 1) {
                        if (state.field[i] == null) {
                            state.field[i] = c;
                            break;
                        }
                    }
                    dealt += 1;
                }
            } else break;
        }

        state.refillHand();
        return state;
    }

    pub fn deinit(self: *GameState) void {
        self.deck.deinit();
        self.enemy_deck.deinit();
        self.discard_pile.deinit();
    }

    pub fn marchField(self: *GameState) void {
        var i: u8 = 0;
        while (i < 4) : (i += 1) {
            if (self.field[i] == null) {
                var j: u8 = i + 1;
                while (j < 4) : (j += 1) {
                    if (self.field[j] != null) {
                        self.field[i] = self.field[j];
                        self.field[j] = null;
                        break;
                    }
                }
            }
        }
    }

    pub fn sacrifice(self: *GameState, hand_idx: usize) bool {
        if (hand_idx >= 4) return false;
        const h_card = self.hand[hand_idx] orelse return false;
        const f_card = self.field[0] orelse return false;

        if (isFaceCard(f_card)) {
            self.lose(.{ .sacrificed = f_card });
        } else if (isFaceCard(h_card)) {
            self.lose(.{ .sacrificed = h_card });
        }

        self.hand[hand_idx] = null;
        self.field[0] = null;
        return true;
    }

    pub fn delay(self: *GameState, hand_indices: [2]usize) !bool {
        if (hand_indices[0] >= 4 or hand_indices[1] >= 4) return false;
        if (hand_indices[0] == hand_indices[1]) return false;
        const h1 = self.hand[hand_indices[0]] orelse return false;
        const h2 = self.hand[hand_indices[1]] orelse return false;
        if (self.field[0] == null) return false;

        if (isFaceCard(h1)) {
            self.lose(.{ .delayed = h1 });
        } else if (isFaceCard(h2)) {
            self.lose(.{ .delayed = h2 });
        }

        const target = self.field[0].?;
        self.field[0] = null;
        try self.enemy_deck.putOnBottom(target);

        self.hand[hand_indices[0]] = null;
        self.hand[hand_indices[1]] = null;
        return true;
    }

    pub fn refillHand(self: *GameState) void {
        for (0..4) |i| {
            if (self.hand[i] == null) {
                if (self.deck.draw()) |c| {
                    self.hand[i] = c;
                } else {
                    if (self.discard_pile.count() > 0) {
                        while (self.discard_pile.draw()) |c| {
                            self.deck.append(c) catch {};
                        }
                        self.deck.shuffle();
                        self.hand[i] = self.deck.draw();
                    }
                }
            }
        }
    }

    /// Checks if the selected hand cards can capture the target field card.
    pub fn canCapture(self: GameState, hand_indices: []const usize, field_idx: usize, _: ?card_mod.Card) bool {
        if (field_idx >= 4) return false;
        const target = self.field[field_idx] orelse return false;
        if (hand_indices.len == 0) return false;

        // Auto-mimic logic: Find the highest value card of the target's suit in hand
        var max_suit_val: u8 = 0;
        for (self.hand) |maybe_card| {
            if (maybe_card) |c| {
                if (c.suit == target.suit and c.rank != .joker) {
                    const v = c.rank.value();
                    if (v > max_suit_val) max_suit_val = v;
                }
            }
        }

        var total_value: u32 = 0;
        for (hand_indices) |idx| {
            const h_card = self.hand[idx] orelse return false;
            if (h_card.rank == .joker) {
                if (max_suit_val == 0) return false; // Joker needs a card to mimic
                total_value += max_suit_val;
            } else {
                if (h_card.suit != target.suit) return false; // Selection must match target suit
                total_value += h_card.rank.value();
            }
        }

        return total_value >= target.rank.value();
    }

    /// Applies the capture if valid.
    pub fn applyCapture(self: *GameState, hand_indices: []const usize, field_idx: usize, joker_mimic: ?card_mod.Card) !bool {
        if (!self.canCapture(hand_indices, field_idx, joker_mimic)) return false;

        const target = self.field[field_idx].?;
        self.field[field_idx] = null;
        try self.discard_pile.append(target);
        self.captured_count += 1;

        for (hand_indices) |idx| {
            const h_card = self.hand[idx].?;
            self.hand[idx] = null;
            try self.discard_pile.append(h_card);
        }

        return true;
    }

    pub fn discardFromHand(self: *GameState, indices: []const usize) !void {
        for (indices) |idx| {
            if (idx < 4) {
                if (self.hand[idx]) |c| {
                    try self.discard_pile.append(c);
                    self.hand[idx] = null;
                }
            }
        }
    }

    /// Refills the field from the enemy deck.
    pub fn drawNextEnemy(self: *GameState) !void {
        // March existing field forward to make room at the back
        self.marchField();

        // Draw a new card to the field if there's room at the back
        if (self.field[3] == null) {
            self.field[3] = self.enemy_deck.draw();
        }

        // March again to move the newly drawn card as far forward as possible
        self.marchField();
    }

    pub fn playCapture(self: *GameState, hand_indices: []const usize, field_idx: usize, joker_mimic: ?Card) !bool {
        if (self.phase != .action) return false;
        if (try self.applyCapture(hand_indices, field_idx, joker_mimic)) {
            try self.endActionPhase();
            return true;
        }
        return false;
    }

    pub fn playSacrifice(self: *GameState, hand_idx: usize) bool {
        if (self.phase != .action) return false;
        if (self.sacrifice(hand_idx)) {
            self.endActionPhase() catch {};
            return true;
        }
        return false;
    }

    pub fn playDelay(self: *GameState, hand_indices: [2]usize) !bool {
        if (self.phase != .action) return false;
        if (try self.delay(hand_indices)) {
            try self.endActionPhase();
            return true;
        }
        return false;
    }

    pub fn playDiscard(self: *GameState, indices: []const usize) !void {
        if (self.phase != .discard) return;
        try self.discardFromHand(indices);
        self.refillHand();
        self.checkGameOver();
        if (self.phase != .game_over) self.phase = .action;
    }

    pub fn endActionPhase(self: *GameState) !void {
        try self.drawNextEnemy();
        self.checkGameOver();
        if (self.phase != .game_over) self.phase = .discard;
    }

    pub fn checkGameOver(self: *GameState) void {
        if (self.is_lost) {
            self.phase = .game_over;
            return;
        }

        // Win condition: Enemy deck empty AND field empty
        var field_empty = true;
        for (self.field) |f| if (f != null) { field_empty = false; };
        
        if (self.enemy_deck.count() == 0 and field_empty) {
            self.is_won = true;
            self.phase = .game_over;
            return;
        }

        // Standard lose condition: Out of options
        // If player deck and discard are empty AND hand empty
        var hand_empty = true;
        for (self.hand) |h| if (h != null) { hand_empty = false; };

        if (hand_empty and self.deck.count() == 0 and self.discard_pile.count() == 0) {
            self.lose(.out_of_cards);
            self.phase = .game_over;
            return;
        }

        // Unwinnable: a face card is left that no remaining player card can capture.
        if (self.findUncapturableFaceCard()) |c| {
            self.lose(.{ .suit_exhausted = c });
            self.phase = .game_over;
        }
    }

    /// Returns a face card still in play (field first, then enemy deck) whose suit the player
    /// no longer holds any card of. Face cards can only be cleared by capture, a capture needs
    /// a card of the target's suit (jokers only mimic one), and a suit can only be regained by
    /// capturing it, so such a card can never be cleared.
    pub fn findUncapturableFaceCard(self: GameState) ?Card {
        for (std.enums.values(card_mod.Suit)) |suit| {
            if (self.playerHasSuit(suit)) continue;
            for (self.field) |maybe_card| if (maybe_card) |c| {
                if (c.suit == suit and isFaceCard(c)) return c;
            };
            for (self.enemy_deck.cards[0..self.enemy_deck.count()]) |c| {
                if (c.suit == suit and isFaceCard(c)) return c;
            }
        }
        return null;
    }

    /// Whether any non-joker card of `suit` is in the player's hand, deck or discard pile.
    fn playerHasSuit(self: GameState, suit: card_mod.Suit) bool {
        for (self.hand) |maybe_card| if (maybe_card) |c| {
            if (c.rank != .joker and c.suit == suit) return true;
        };
        for ([_]*const Deck{ &self.deck, &self.discard_pile }) |d| {
            for (d.cards[0..d.count()]) |c| {
                if (c.rank != .joker and c.suit == suit) return true;
            }
        }
        return false;
    }
};
