#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "z80ex.h"

enum {
    MEMORY_SIZE = 65536,
    LOAD_ADDRESS = 0x0100,
    RETURN_ADDRESS = 0x0080,
    STACK_ADDRESS = 0xf000,
    BOARD_SIZE = 36,
    PLAYER_CATS = 4,
    PLAYER_KITTENS = 5,
    MAX_STEPS = 1000000
};

enum Piece {
    EMPTY = 0,
    P1_CAT = 1,
    P1_KITTEN = 2,
    P2_CAT = 3,
    P2_KITTEN = 4
};

struct Symbols {
    uint16_t board;
    uint16_t cursor_col;
    uint16_t cursor_row;
    uint16_t cursor_piece;
    uint16_t simulation_mode;
    uint16_t player1;
    uint16_t player2;
    uint16_t boop;
    uint16_t boop_cat;
    uint16_t match_state;
    uint16_t collect_trio_candidates;
    uint16_t candidate_list;
    uint16_t candidate_count;
    uint16_t graduate_or_win;
    uint16_t wait_vsync_start;
    uint16_t check_cat_lines;
    uint16_t last_move_row;
    uint16_t declare_winner;
    uint16_t ai_choose_trio;
    uint16_t ai_choose_graduate;
    uint16_t graduate_candidates;
    uint16_t graduate_candidate_count;
};

struct Machine {
    uint8_t memory[MEMORY_SIZE];
    uint8_t image[MEMORY_SIZE];
    struct Symbols symbols;
    Z80EX_CONTEXT *cpu;
};

static int tests_run;
static int tests_failed;

static Z80EX_BYTE memory_read(Z80EX_CONTEXT *cpu, Z80EX_WORD address,
                              int m1_state, void *user_data) {
    struct Machine *machine = user_data;
    (void)cpu;
    (void)m1_state;
    return machine->memory[address];
}

static void memory_write(Z80EX_CONTEXT *cpu, Z80EX_WORD address,
                         Z80EX_BYTE value, void *user_data) {
    struct Machine *machine = user_data;
    (void)cpu;
    machine->memory[address] = value;
}

static Z80EX_BYTE port_read(Z80EX_CONTEXT *cpu, Z80EX_WORD port,
                            void *user_data) {
    (void)cpu;
    (void)port;
    (void)user_data;
    return 0xff;
}

static void port_write(Z80EX_CONTEXT *cpu, Z80EX_WORD port,
                       Z80EX_BYTE value, void *user_data) {
    (void)cpu;
    (void)port;
    (void)value;
    (void)user_data;
}

static Z80EX_BYTE interrupt_read(Z80EX_CONTEXT *cpu, void *user_data) {
    (void)cpu;
    (void)user_data;
    return 0xff;
}

static void die(const char *message, const char *path) {
    if (path != NULL) {
        fprintf(stderr, "%s: %s: %s\n", message, path, strerror(errno));
    } else {
        fprintf(stderr, "%s\n", message);
    }
    exit(EXIT_FAILURE);
}

static void load_binary(struct Machine *machine, const char *path) {
    FILE *file = fopen(path, "rb");
    size_t capacity = MEMORY_SIZE - LOAD_ADDRESS;
    size_t size;

    if (file == NULL) die("cannot open game binary", path);
    size = fread(machine->image + LOAD_ADDRESS, 1, capacity, file);
    if (ferror(file)) die("cannot read game binary", path);
    if (!feof(file)) die("game binary does not fit in Z80 memory", NULL);
    fclose(file);
    if (size == 0) die("game binary is empty", NULL);
}

static uint16_t *symbol_slot(struct Symbols *symbols, const char *name) {
    if (!strcmp(name, "_match_board")) return &symbols->board;
    if (!strcmp(name, "_cursor_col")) return &symbols->cursor_col;
    if (!strcmp(name, "_cursor_row")) return &symbols->cursor_row;
    if (!strcmp(name, "_cursor_piece")) return &symbols->cursor_piece;
    if (!strcmp(name, "_match_simulation_mode")) return &symbols->simulation_mode;
    if (!strcmp(name, "man_match_player1")) return &symbols->player1;
    if (!strcmp(name, "man_match_player2")) return &symbols->player2;
    if (!strcmp(name, "_match_boop")) return &symbols->boop;
    if (!strcmp(name, "_match_boop_cat")) return &symbols->boop_cat;
    if (!strcmp(name, "_match_state")) return &symbols->match_state;
    if (!strcmp(name, "_match_collect_trio_candidates")) return &symbols->collect_trio_candidates;
    if (!strcmp(name, "_match_candidate_list")) return &symbols->candidate_list;
    if (!strcmp(name, "_match_candidate_count")) return &symbols->candidate_count;
    if (!strcmp(name, "_match_graduate_or_win")) return &symbols->graduate_or_win;
    if (!strcmp(name, "cpct_waitVSYNCStart_asm")) return &symbols->wait_vsync_start;
    if (!strcmp(name, "_match_check_cat_lines")) return &symbols->check_cat_lines;
    if (!strcmp(name, "_last_move_row")) return &symbols->last_move_row;
    if (!strcmp(name, "_match_declare_winner")) return &symbols->declare_winner;
    if (!strcmp(name, "_ai_choose_trio")) return &symbols->ai_choose_trio;
    if (!strcmp(name, "_ai_choose_graduate")) return &symbols->ai_choose_graduate;
    if (!strcmp(name, "_match_graduate_candidates")) return &symbols->graduate_candidates;
    if (!strcmp(name, "_match_graduate_candidate_count")) return &symbols->graduate_candidate_count;
    return NULL;
}

static void load_symbols(struct Machine *machine, const char *path) {
    FILE *file = fopen(path, "r");
    char line[256];
    char name[128];
    unsigned address;

    if (file == NULL) die("cannot open linker symbols", path);
    while (fgets(line, sizeof line, file) != NULL) {
        uint16_t *slot;
        if (sscanf(line, "DEF %127s 0x%x", name, &address) != 2) continue;
        slot = symbol_slot(&machine->symbols, name);
        if (slot != NULL && address < MEMORY_SIZE) *slot = (uint16_t)address;
    }
    fclose(file);

    if (!machine->symbols.board || !machine->symbols.cursor_col ||
        !machine->symbols.cursor_row || !machine->symbols.cursor_piece ||
        !machine->symbols.simulation_mode || !machine->symbols.player1 ||
        !machine->symbols.player2 || !machine->symbols.boop ||
        !machine->symbols.boop_cat || !machine->symbols.match_state ||
        !machine->symbols.collect_trio_candidates ||
        !machine->symbols.candidate_list || !machine->symbols.candidate_count ||
        !machine->symbols.graduate_or_win || !machine->symbols.wait_vsync_start ||
        !machine->symbols.check_cat_lines || !machine->symbols.last_move_row ||
        !machine->symbols.declare_winner || !machine->symbols.ai_choose_trio ||
        !machine->symbols.ai_choose_graduate ||
        !machine->symbols.graduate_candidates ||
        !machine->symbols.graduate_candidate_count) {
        die("one or more required symbols are missing from the .noi file", NULL);
    }

    /* cpct_waitVSYNCStart_asm polls real CRTC hardware — there's no VSYNC
     * in this headless CPU-only emulation, so any routine that calls it
     * (via sys_util_delay, used by real-time blink animations like
     * _match_blink_cats_hud) would spin until the instruction budget runs
     * out. Patch it to an immediate RET: harmless for pure rules logic,
     * which never depends on frame timing. */
    machine->image[machine->symbols.wait_vsync_start] = 0xc9; /* ret */

    /* _match_declare_winner shows a "PLAYER X WINS" window and blocks on
     * sys_messages_show's wait-for-keypress — no real keyboard exists here
     * either. Patch it to an immediate RET too: win-line tests instead
     * observe the win-branch's own side effect (_last_move_row cleared to
     * 0xFF right before the call) as proof the line was detected. */
    machine->image[machine->symbols.declare_winner] = 0xc9; /* ret */
}

static void reset_fixture(struct Machine *machine) {
    memcpy(machine->memory, machine->image, MEMORY_SIZE);
    memset(machine->memory + machine->symbols.board, EMPTY, BOARD_SIZE);
    memset(machine->memory + machine->symbols.player1, 0, 6);
    memset(machine->memory + machine->symbols.player2, 0, 6);
    machine->memory[machine->symbols.simulation_mode] = 1;
    machine->memory[RETURN_ADDRESS] = 0x76; /* HALT */
    z80ex_reset(machine->cpu);
}

static uint8_t *cell(struct Machine *machine, int row, int col) {
    return &machine->memory[machine->symbols.board + row * 6 + col];
}

static void place(struct Machine *machine, int row, int col, enum Piece piece) {
    *cell(machine, row, col) = (uint8_t)piece;
}

static void run_routine(struct Machine *machine, uint16_t address) {
    unsigned steps;
    uint16_t sp = STACK_ADDRESS - 2;

    /* A previous isolated call ends at HALT; clear that CPU latch while
     * retaining the board and candidate list for a follow-up call. */
    z80ex_reset(machine->cpu);
    machine->memory[sp] = RETURN_ADDRESS & 0xff;
    machine->memory[sp + 1] = RETURN_ADDRESS >> 8;
    z80ex_set_reg(machine->cpu, regSP, sp);
    z80ex_set_reg(machine->cpu, regPC, address);

    for (steps = 0; steps < MAX_STEPS; ++steps) {
        z80ex_step(machine->cpu);
        if (z80ex_doing_halt(machine->cpu)) return;
    }
    die("Z80 routine did not return before the instruction limit", NULL);
}

static void boop_from(struct Machine *machine, int row, int col, int cat) {
    machine->memory[machine->symbols.cursor_row] = (uint8_t)row;
    machine->memory[machine->symbols.cursor_col] = (uint8_t)col;
    machine->memory[machine->symbols.cursor_piece] = cat ? 0 : 1;
    run_routine(machine, cat ? machine->symbols.boop_cat : machine->symbols.boop);
}

static void collect_trio_candidates(struct Machine *machine, int active_player) {
    /* _match_state: 0 = P1 active, 1 = P2 active */
    machine->memory[machine->symbols.match_state] = (uint8_t)active_player;
    run_routine(machine, machine->symbols.collect_trio_candidates);
}

static int candidate_count(struct Machine *machine) {
    return machine->memory[machine->symbols.candidate_count];
}

static int candidate_list_contains(struct Machine *machine, int window_index) {
    int count = candidate_count(machine);
    int i;
    for (i = 0; i < count; ++i) {
        if (machine->memory[machine->symbols.candidate_list + i] == window_index) return 1;
    }
    return 0;
}

/* _last_move_row starts at 0xFF by default (its own reset value), so a
 * distinct sentinel is needed to tell "cleared by the win branch" apart
 * from "untouched". */
enum { LAST_MOVE_ROW_SENTINEL = 0x2a };

static void check_cat_lines(struct Machine *machine, int active_player) {
    machine->memory[machine->symbols.match_state] = (uint8_t)active_player;
    machine->memory[machine->symbols.last_move_row] = LAST_MOVE_ROW_SENTINEL;
    run_routine(machine, machine->symbols.check_cat_lines);
}

static int cat_line_win_detected(struct Machine *machine) {
    return machine->memory[machine->symbols.last_move_row] == 0xff;
}

/* Runs _match_graduate_or_win(A=player). Only safe to call when at least
 * one on-board kitten exists for that player — the "no kitten found" branch
 * tail-calls _match_declare_winner, which blocks on a keypress the headless
 * harness can never supply. */
static void graduate_or_win(struct Machine *machine, int player) {
    uint16_t sp = STACK_ADDRESS - 2;
    machine->memory[sp] = RETURN_ADDRESS & 0xff;
    machine->memory[sp + 1] = RETURN_ADDRESS >> 8;
    z80ex_set_reg(machine->cpu, regSP, sp);
    z80ex_set_reg(machine->cpu, regAF, ((uint16_t)player) << 8);
    z80ex_set_reg(machine->cpu, regPC, machine->symbols.graduate_or_win);
    {
        unsigned steps;
        for (steps = 0; steps < MAX_STEPS; ++steps) {
            z80ex_step(machine->cpu);
            if (z80ex_doing_halt(machine->cpu)) return;
        }
        die("Z80 routine did not return before the instruction limit", NULL);
    }
}

static void report(const char *name, int passed) {
    ++tests_run;
    if (passed) {
        printf("ok %d - %s\n", tests_run, name);
    } else {
        ++tests_failed;
        printf("not ok %d - %s\n", tests_run, name);
    }
}

static int board_equals(struct Machine *machine, const uint8_t expected[BOARD_SIZE]) {
    return memcmp(machine->memory + machine->symbols.board,
                  expected, BOARD_SIZE) == 0;
}

static void test_kitten_pushes_kitten(struct Machine *machine) {
    uint8_t expected[BOARD_SIZE] = {0};
    reset_fixture(machine);
    place(machine, 2, 2, P1_KITTEN);
    place(machine, 2, 3, P2_KITTEN);
    expected[2 * 6 + 2] = P1_KITTEN;
    expected[2 * 6 + 4] = P2_KITTEN;
    boop_from(machine, 2, 2, 0);
    report("a kitten pushes an adjacent kitten", board_equals(machine, expected));
}

static void test_kitten_does_not_push_cat(struct Machine *machine) {
    uint8_t expected[BOARD_SIZE] = {0};
    reset_fixture(machine);
    place(machine, 2, 2, P1_KITTEN);
    place(machine, 2, 3, P2_CAT);
    expected[2 * 6 + 2] = P1_KITTEN;
    expected[2 * 6 + 3] = P2_CAT;
    boop_from(machine, 2, 2, 0);
    report("a kitten does not push a cat", board_equals(machine, expected));
}

static void test_cat_pushes_cat(struct Machine *machine) {
    uint8_t expected[BOARD_SIZE] = {0};
    reset_fixture(machine);
    place(machine, 3, 3, P1_CAT);
    place(machine, 2, 2, P2_CAT);
    expected[3 * 6 + 3] = P1_CAT;
    expected[1 * 6 + 1] = P2_CAT;
    boop_from(machine, 3, 3, 1);
    report("a cat pushes another cat diagonally", board_equals(machine, expected));
}

static void test_occupied_destination_blocks_push(struct Machine *machine) {
    uint8_t expected[BOARD_SIZE] = {0};
    reset_fixture(machine);
    place(machine, 2, 1, P1_CAT);
    place(machine, 2, 2, P2_KITTEN);
    place(machine, 2, 3, P1_KITTEN);
    memcpy(expected, machine->memory + machine->symbols.board, BOARD_SIZE);
    boop_from(machine, 2, 1, 1);
    report("an occupied destination blocks a push", board_equals(machine, expected));
}

static void test_kitten_ejection_returns_reserve(struct Machine *machine) {
    uint8_t expected[BOARD_SIZE] = {0};
    reset_fixture(machine);
    place(machine, 0, 1, P1_KITTEN);
    place(machine, 0, 0, P2_KITTEN);
    expected[0 * 6 + 1] = P1_KITTEN;
    boop_from(machine, 0, 1, 0);
    report("an ejected P2 kitten returns to its reserve",
           board_equals(machine, expected) &&
           machine->memory[machine->symbols.player2 + PLAYER_KITTENS] == 1);
}

static void test_cat_ejection_returns_reserve(struct Machine *machine) {
    uint8_t expected[BOARD_SIZE] = {0};
    reset_fixture(machine);
    place(machine, 4, 5, P2_CAT);
    place(machine, 5, 5, P1_CAT);
    expected[4 * 6 + 5] = P2_CAT;
    boop_from(machine, 4, 5, 1);
    report("an ejected P1 cat returns to its reserve",
           board_equals(machine, expected) &&
           machine->memory[machine->symbols.player1 + PLAYER_CATS] == 1);
}

static void test_all_eight_directions(struct Machine *machine) {
    static const int directions[8][2] = {
        {-1, -1}, {-1, 0}, {-1, 1}, {0, -1},
        {0, 1}, {1, -1}, {1, 0}, {1, 1}
    };
    uint8_t expected[BOARD_SIZE] = {0};
    int i;
    reset_fixture(machine);
    place(machine, 2, 2, P1_CAT);
    expected[2 * 6 + 2] = P1_CAT;
    for (i = 0; i < 8; ++i) {
        int row = 2 + directions[i][0];
        int col = 2 + directions[i][1];
        int dest_row = 2 + 2 * directions[i][0];
        int dest_col = 2 + 2 * directions[i][1];
        place(machine, row, col, P2_KITTEN);
        expected[dest_row * 6 + dest_col] = P2_KITTEN;
    }
    boop_from(machine, 2, 2, 1);
    report("a cat applies boop in all eight directions", board_equals(machine, expected));
}

/* Window-table indices (_match_threat_windows, match.s): 0 = horizontal
 * (0,1,2), 24 = vertical (0,6,12), 48 = diagonal "\" (0,7,14). */
enum { WINDOW_H_0_1_2 = 0, WINDOW_V_0_6_12 = 24, WINDOW_DIAG1_0_7_14 = 48 };

static void test_trio_single_horizontal_candidate(struct Machine *machine) {
    reset_fixture(machine);
    place(machine, 0, 0, P1_KITTEN);
    place(machine, 0, 1, P1_KITTEN);
    place(machine, 0, 2, P1_KITTEN);
    collect_trio_candidates(machine, 0);
    report("a single horizontal trio yields exactly one candidate",
           candidate_count(machine) == 1 &&
           candidate_list_contains(machine, WINDOW_H_0_1_2));
}

static void test_trio_overlapping_candidates_both_kept(struct Machine *machine) {
    /* (0,0)-(0,1)-(0,2) horizontal and (0,0)-(1,0)-(2,0) vertical share
     * cell (0,0) — decision: overlapping trios must both surface as
     * separate candidates (detected against the un-mutated board). */
    reset_fixture(machine);
    place(machine, 0, 0, P1_KITTEN);
    place(machine, 0, 1, P1_KITTEN);
    place(machine, 0, 2, P1_KITTEN);
    place(machine, 1, 0, P1_KITTEN);
    place(machine, 2, 0, P1_KITTEN);
    collect_trio_candidates(machine, 0);
    report("overlapping horizontal and vertical trios both appear as candidates",
           candidate_count(machine) == 2 &&
           candidate_list_contains(machine, WINDOW_H_0_1_2) &&
           candidate_list_contains(machine, WINDOW_V_0_6_12));
}

static void test_trio_all_cats_window_excluded(struct Machine *machine) {
    /* Three cats in a row is a WIN, resolved by _match_check_cat_lines —
     * it must not also show up as a "choose a trio" candidate. */
    reset_fixture(machine);
    place(machine, 0, 0, P1_CAT);
    place(machine, 0, 1, P1_CAT);
    place(machine, 0, 2, P1_CAT);
    collect_trio_candidates(machine, 0);
    report("an all-cats window is excluded from trio candidates (win-check handles it)",
           candidate_count(machine) == 0);
}

static void test_trio_mixed_cat_kitten_is_valid_candidate(struct Machine *machine) {
    reset_fixture(machine);
    place(machine, 0, 0, P1_CAT);
    place(machine, 0, 1, P1_CAT);
    place(machine, 0, 2, P1_KITTEN);
    collect_trio_candidates(machine, 0);
    report("a mixed cat/kitten trio (at least one kitten) is a valid candidate",
           candidate_count(machine) == 1 &&
           candidate_list_contains(machine, WINDOW_H_0_1_2));
}

static void test_trio_inactive_player_pieces_ignored(struct Machine *machine) {
    /* _match_state = 0 means P1 is active; a P2 trio must not be offered
     * as a candidate on P1's turn (only the active player's own lines
     * are ever resolved — see _match_is_inactive_piece). */
    reset_fixture(machine);
    place(machine, 0, 0, P2_KITTEN);
    place(machine, 0, 1, P2_KITTEN);
    place(machine, 0, 2, P2_KITTEN);
    collect_trio_candidates(machine, 0);
    report("the inactive player's trio is not offered as a candidate",
           candidate_count(machine) == 0);
}

static void test_trio_diagonal_candidate_detected(struct Machine *machine) {
    reset_fixture(machine);
    place(machine, 0, 0, P1_KITTEN);
    place(machine, 1, 1, P1_KITTEN);
    place(machine, 2, 2, P1_KITTEN);
    collect_trio_candidates(machine, 0);
    report("a diagonal trio is detected as a candidate",
           candidate_count(machine) == 1 &&
           candidate_list_contains(machine, WINDOW_DIAG1_0_7_14));
}

static void test_ai_chooses_stronger_trio(struct Machine *machine) {
    uint8_t before[BOARD_SIZE];
    reset_fixture(machine);
    place(machine, 0, 0, P2_KITTEN);
    place(machine, 0, 1, P2_KITTEN);
    place(machine, 0, 2, P2_KITTEN);
    place(machine, 1, 1, P2_KITTEN); /* extra pair with the first trio */
    place(machine, 2, 5, P2_KITTEN);
    place(machine, 3, 5, P2_KITTEN);
    place(machine, 4, 5, P2_KITTEN);
    collect_trio_candidates(machine, 1);
    memcpy(before, machine->memory + machine->symbols.board, BOARD_SIZE);
    run_routine(machine, machine->symbols.ai_choose_trio);
    report("AI chooses the later trio that preserves more pairs",
           candidate_count(machine) == 2 &&
           (z80ex_get_reg(machine->cpu, regAF) >> 8) == 46 &&
           board_equals(machine, before));
}

static void test_ai_preserves_winning_cat_line(struct Machine *machine) {
    reset_fixture(machine);
    place(machine, 0, 0, P2_CAT);
    place(machine, 0, 1, P2_CAT);
    place(machine, 0, 2, P2_CAT);
    place(machine, 1, 0, P2_KITTEN);
    place(machine, 2, 0, P2_KITTEN);
    place(machine, 2, 5, P2_KITTEN);
    place(machine, 3, 5, P2_KITTEN);
    place(machine, 4, 5, P2_KITTEN);
    collect_trio_candidates(machine, 1);
    run_routine(machine, machine->symbols.ai_choose_trio);
    report("AI preserves an immediate cat-line win when choosing a trio",
           candidate_count(machine) == 2 &&
           (z80ex_get_reg(machine->cpu, regAF) >> 8) == 46 &&
           *cell(machine, 0, 0) == P2_CAT);
}

static void test_ai_graduates_less_connected_kitten(struct Machine *machine) {
    uint8_t before[BOARD_SIZE];
    reset_fixture(machine);
    place(machine, 1, 1, P2_KITTEN);
    place(machine, 1, 2, P2_CAT);
    place(machine, 2, 1, P2_CAT);
    place(machine, 5, 5, P2_KITTEN);
    machine->memory[machine->symbols.graduate_candidates] = 7;
    machine->memory[machine->symbols.graduate_candidates + 1] = 35;
    machine->memory[machine->symbols.graduate_candidate_count] = 2;
    memcpy(before, machine->memory + machine->symbols.board, BOARD_SIZE);
    run_routine(machine, machine->symbols.ai_choose_graduate);
    report("AI graduates the later kitten and preserves connected pieces",
           (z80ex_get_reg(machine->cpu, regAF) >> 8) == 35 &&
           board_equals(machine, before));
}

static void test_graduate_single_kitten_auto_graduates(struct Machine *machine) {
    /* Reserve is already 0/0 after reset_fixture. Exactly 1 on-board
     * kitten must graduate directly, no choice UI (that path needs real
     * keyboard input the headless harness can't supply — see
     * _match_graduate_choice_ui). With 2+ kittens this would now block
     * on player input instead of auto-picking, unlike the old behaviour. */
    reset_fixture(machine);
    place(machine, 1, 4, P1_KITTEN);   /* offset 10 */
    graduate_or_win(machine, 1);
    report("graduation auto-resolves when exactly one on-board kitten exists",
           *cell(machine, 1, 4) == EMPTY &&
           machine->memory[machine->symbols.player1 + PLAYER_CATS] == 1 &&
           machine->memory[machine->symbols.player1 + PLAYER_KITTENS] == 0);
}

static void test_cat_line_horizontal_win_detected(struct Machine *machine) {
    reset_fixture(machine);
    place(machine, 0, 0, P1_CAT);
    place(machine, 0, 1, P1_CAT);
    place(machine, 0, 2, P1_CAT);
    check_cat_lines(machine, 0);
    report("3 active-player cats in a row is detected as a win",
           cat_line_win_detected(machine));
}

static void test_cat_line_vertical_win_detected(struct Machine *machine) {
    reset_fixture(machine);
    place(machine, 0, 3, P2_CAT);
    place(machine, 1, 3, P2_CAT);
    place(machine, 2, 3, P2_CAT);
    check_cat_lines(machine, 1);
    report("3 active-player cats in a column is detected as a win",
           cat_line_win_detected(machine));
}

static void test_cat_line_diagonal_win_detected(struct Machine *machine) {
    reset_fixture(machine);
    place(machine, 3, 0, P1_CAT);
    place(machine, 4, 1, P1_CAT);
    place(machine, 5, 2, P1_CAT);
    check_cat_lines(machine, 0);
    report("3 active-player cats diagonally is detected as a win",
           cat_line_win_detected(machine));
}

static void test_cat_line_wrong_colour_no_win(struct Machine *machine) {
    /* P2 is active but the 3-in-a-row on the board is P1's cats — only
     * the active player's own colour can win on their turn. */
    reset_fixture(machine);
    place(machine, 0, 0, P1_CAT);
    place(machine, 0, 1, P1_CAT);
    place(machine, 0, 2, P1_CAT);
    check_cat_lines(machine, 1);
    report("the inactive player's cat line does not trigger a win",
           !cat_line_win_detected(machine));
}

static void test_cat_line_kittens_do_not_win(struct Machine *machine) {
    reset_fixture(machine);
    place(machine, 0, 0, P1_KITTEN);
    place(machine, 0, 1, P1_KITTEN);
    place(machine, 0, 2, P1_KITTEN);
    check_cat_lines(machine, 0);
    report("3 kittens in a row is not a cat-line win",
           !cat_line_win_detected(machine));
}

static void test_cat_line_two_cats_no_win(struct Machine *machine) {
    reset_fixture(machine);
    place(machine, 0, 0, P1_CAT);
    place(machine, 0, 1, P1_CAT);
    check_cat_lines(machine, 0);
    report("only 2 cats in a row is not a win",
           !cat_line_win_detected(machine));
}

int main(int argc, char **argv) {
    struct Machine machine;

    if (argc != 3) {
        fprintf(stderr, "usage: %s GAME.bin GAME.noi\n", argv[0]);
        return EXIT_FAILURE;
    }
    memset(&machine, 0, sizeof machine);
    load_binary(&machine, argv[1]);
    load_symbols(&machine, argv[2]);
    machine.cpu = z80ex_create(memory_read, &machine, memory_write, &machine,
                               port_read, &machine, port_write, &machine,
                               interrupt_read, &machine);
    if (machine.cpu == NULL) die("cannot create Z80 emulator", NULL);

    printf("TAP version 13\n");
    test_kitten_pushes_kitten(&machine);
    test_kitten_does_not_push_cat(&machine);
    test_cat_pushes_cat(&machine);
    test_occupied_destination_blocks_push(&machine);
    test_kitten_ejection_returns_reserve(&machine);
    test_cat_ejection_returns_reserve(&machine);
    test_all_eight_directions(&machine);
    test_trio_single_horizontal_candidate(&machine);
    test_trio_overlapping_candidates_both_kept(&machine);
    test_trio_all_cats_window_excluded(&machine);
    test_trio_mixed_cat_kitten_is_valid_candidate(&machine);
    test_trio_inactive_player_pieces_ignored(&machine);
    test_trio_diagonal_candidate_detected(&machine);
    test_ai_chooses_stronger_trio(&machine);
    test_ai_preserves_winning_cat_line(&machine);
    test_ai_graduates_less_connected_kitten(&machine);
    test_graduate_single_kitten_auto_graduates(&machine);
    test_cat_line_horizontal_win_detected(&machine);
    test_cat_line_vertical_win_detected(&machine);
    test_cat_line_diagonal_win_detected(&machine);
    test_cat_line_wrong_colour_no_win(&machine);
    test_cat_line_kittens_do_not_win(&machine);
    test_cat_line_two_cats_no_win(&machine);
    printf("1..%d\n", tests_run);

    z80ex_destroy(machine.cpu);
    if (tests_failed) {
        fprintf(stderr, "%d of %d tests failed\n", tests_failed, tests_run);
        return EXIT_FAILURE;
    }
    printf("All %d Z80 rules tests passed.\n", tests_run);
    return EXIT_SUCCESS;
}
