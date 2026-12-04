# How practice works

What Lexi does today, why, and where it falls short. As of 2026-11-28.

The order is built by `PracticeQueueService`. It aims to keep cards from coming in the same order time after time, which teaches the order instead of the cards, and to bring new cards in at a pace that can be kept up.

## 1. A practice session

```text
 Practice ──▶ front of a card ──▶ tap to flip ──▶ Again · Hard · Good · Easy ──▶ next card
              "x cards left"                      each shows when it would return
                                                            │
                                                            │ nothing ready
                                                            ▼
                                  "Nothing to Practice"
                                  "Next card in …"             the card appears by itself
                                  [Learn More New Cards]       if new cards are waiting
```

## 2. A card's life

```text
            first rating
  NEW ───────────────────────▶ LEARNING          back in minutes: 1m · 6m · 10m
   │     Again, Hard, Good          │
   │                                │ Good on the 10m step, or Easy
   │ Easy                           ▼
   └──────────────────────────▶   REVIEW         back in days, further apart each time
                                  │    ▲         e.g. all "Good": 2d → 11d → 46d → 163d
                            Again │    │ Good or Easy
                                  ▼    │
                                RELEARNING       back in 10m
```

FSRS decides **when** each card comes back. Everything below is about **which ready card you see next**.

## 3. What goes into the queue

```text
 All cards in the deck
   │
   ├─ Learning / relearning ── due time ────────────────────────▶ ready
   ├─ Review ───────────────── due time − random head start ───▶ ready
   ├─ New ──────────────────── one of TODAY'S new cards ───────▶ ready
   └─ everything else ─────────────────────────────────────────▶ left out
```

| | Rule |
| --- | --- |
| Learning cards | Ready exactly at their due time ("1m" = 60 s), so a countdown is true |
| Head start on reviews | Up to 1 hour early, never late ("1d" = 23–24 h) |
| New cards | Never rated; ready only if among today's (section 5) |
| Study day | Starts at "Next Day Starts At" (4am by default) |
| Reviews | **Never limited** |

Without the random head start, reviews rated together would come back in the order they were rated. Stored due dates and the rating buttons don't include it. Learning cards have no delay (decided 2026-12-01): when several are ready together they are shuffled, and the only order left is that the first to come due comes first.

## 4. The order

```text
 ┌───────────────────────────┐   ┌──────────────────────────────────────────┐
 │ 1. LEARNING, shuffled     │──▶│ 2. REVIEWS, shuffled                     │
 │    their timing matters,  │   │    with today's NEW cards mixed in       │
 │    so they go first       │   │    R R R R N R R R R N R R R R N R R …   │
 └───────────────────────────┘   └──────────────────────────────────────────┘
```

`R` = review, `N` = new card. Reviews are shuffled however overdue they are. A card that becomes ready while another is on screen waits until that one is rated. The queue is then rebuilt, so a learning card goes ahead of the reviews.

**Mixing:** one new card after every 4 reviews, counting those done today since the last new card, so short visits still reach new cards. With few reviews they come closer together, and any left when the reviews run out go at the end:

| Reviews | New | What you see |
| ---: | ---: | --- |
| 30 | 3 | `RRRR N RRRR N RRRR N RRRRRRRRRRRRRRRRRR` |
| 12 | 6 | `RR N RR N RR N RR N RR N RR N` |
| 3 | 6 | `R N R N R N N N N` |
| 0 | 4 | `N N N N` |

### What "random" means here

Each is a pseudo-random number made from the card's ID and the values below (`PracticeQueueService.scramble`), so it holds exactly as long as they do:

| What | Made from | So it |
| --- | --- | --- |
| Place in the queue | This visit to Practice and the card's last review | holds while the queue is rebuilt, and changes next visit or once rated again |
| Early start or extra wait | When the card was rated | is the same after a relaunch and on every device |
| Which new cards, among those added the same day | Today's study day | is the same all day, on every screen and device |

## 5. Today's new cards

```text
  Deck: 500 never-practiced cards
            │
            ▼
   ┌────────────────────┐   PICK: the most recently added cards first,
   │ 10 per deck, a day │◀─       random among those added the same day
   └────────────────────┘   SHOW: in an order shuffled on each visit
            │  all done?
            ▼
   "Nothing to Practice"  ──▶ [Learn More New Cards] ──▶ warning ──▶ +10, today only
```

The daily number (0–100, in steps of 5) is set when you import a deck, and any time in its settings. Cards first rated since the study day began use it up. At 0, new cards are paused: reviews carry on, and [Learn More New Cards] still works.

### Newest cards first

```text
  Unseen:   [ added today ] [ added last week ] [ downloaded deck, written long ago … ]
             picked 1st       picked 2nd          picked after those
```

Typed and imported cards are treated alike; only the date added counts. A `.lexideck`'s cards keep the dates they were written, while cards added from a `.lexicards` file count as added when imported.

### A fresh 500-card deck

| Day | You get |
| --- | --- |
| 1 | 10 new cards, returning within minutes |
| 2 | 10 new, plus any you struggled with |
| 3 | About 10 reviews from day 1, mixed with 10 new |
| ~50 | Every card has been seen |

## 6. What the screens count

| Where | Counts |
| --- | --- |
| Home, **Due Now** | Ready learning cards and reviews, plus today's remaining new cards |
| Home, **Later Today** | Practiced cards that become ready before **midnight** |
| Practice, "**x cards left**" | The queue, including the card on screen |
| Card list, **Later Today** filter | The same cards as Home's Later Today (there is no Due Now filter: Practice shows those) |

## 7. Pros and cons

| Pros | Why it matters |
| --- | --- |
| Order changes every visit, in every group | You learn the words, not the sequence |
| Short-timer cards come first | "1m" and "10m" mean what they say |
| Reviews are never limited | Nothing due is hidden from you |
| New cards arrive at a steady pace | A downloaded deck doesn't arrive all at once |
| Newest cards come first | A captured word can't get lost behind a big downloaded deck |
| Pace chosen at import | A downloaded deck starts at the speed you want |
| New cards are mixed in | They keep arriving even when you're behind |

| Cons and limits | Detail |
| --- | --- |
| **Backlog with big decks** | Limited time plus a large deck leaves reviews overdue (section 8) |
| Stopping early is luck of the draw | Reviews are random, so the most overdue may not come up |
| Slower start for the eager | The daily number didn't improve 6-month memory in simulation; it keeps days manageable |
| Older unseen cards can wait | Anything added later goes ahead, including a big import |
| Reviews can come early | Up to an hour, so "1d" may be 23 hours |
| The limit is per deck | Three active decks can bring 30 new cards a day |
| Offline devices can add up | Unsynced devices pick the same new cards if they hold the same ones; otherwise each brings in its own |
| Two "days" | "Later Today" ends at midnight, but new cards reset at 4am |
| Cards far apart keep their order | Waiting with nothing else, you get cards rated over an hour apart (reviews) or minutes apart (learning) in that order |
| The count can rise | A learning card rejoins when its timer ends |
| Not exported | A shared deck doesn't carry its daily number; you pick it when importing |

## 8. Should new cards pause when you're behind?

The idea: no new cards while more than 20 reviews are left over from earlier days.

**Simulated:** one year, a 4,000-card deck, 10 new a day, about the same number of answers under both rules, averaged over 6 runs. It uses Lexi's scheduler with a simplified copy of the queue rules.

**Words remembered at the end of the year**

```text
 20 answers/day   as built  █████████                                 910
                  pause     ████████                                  757

 40 answers/day   as built  ██████████████████                      1,823
                  pause     ███████████████                         1,458

 80 answers/day   as built  ████████████████████████████████        3,247
                  pause     ██████████████████████████              2,556
```

| 40 answers a day | As built | With pause |
| --- | ---: | ---: |
| Words seen | 2,019 | 1,539 |
| **Words remembered** | **1,823** | 1,458 |
| **Still remembered 90 days after stopping** | **1,651** | 1,339 |
| Long-lasting memories (30+ days) | **1,464** | 1,341 |
| Chance of remembering a seen word | 90% | **95%** |
| Reviews overdue | 637 | **33** |

The same pattern held at every pace, including 4 days a week. With a 500-card deck at 20 answers a day the two rules came out the same. A softer version (new cards only after all reviews, while behind) matched the pause.

### Recommendation: don't add the pause

For the same effort, the current behavior left **20–34% more words remembered**, and **19–33% more** three months later. The pause gave a tidier backlog and about 3–5 points better recall per word. Anyone who prefers that can lower **New Cards per Day**.

### How solid is this?

| Evidence | What it says | Limit |
| --- | --- | --- |
| **Experiment:** [Cepeda et al., 2008](https://www.evullab.org/pdf/CepedaVulRohrerWixtedPashler-PS-2008.pdf), 1,354 people | Reviewing later than ideal costs "much smaller" amounts than reviewing too soon, so being overdue is less harmful than it feels | Facts reviewed once, not a card app with a backlog |
| **Experiment:** [Nakata & Webb, 2016](https://www.cambridge.org/core/journals/studies-in-second-language-acquisition/article/does-studying-vocabulary-in-smaller-sets-increase-learning/E17B75ABAE1300734AF014C363D59FBC) (abstract read) | With equal spacing, studying words in small or large sets made little difference | Sets within a study session, not new cards per day |
| **Advice:** [Anki manual](https://docs.ankiweb.net/deck-options.html) | Pause new cards while behind, so the backlog doesn't grow | About workload; it argues for the pause |
| **Simulation** (above) | More words remembered without the pause | The imagined learner forgets exactly as the scheduler predicts; it never gets discouraged or quits |

**Nothing found tests this pause rule on real people**, and "20" has no research behind it. The main risk of the recommendation isn't memory: a backlog of hundreds may put someone off practicing.
