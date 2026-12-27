# snip

Reads the syntax of CSS, for programs that look into style sheets and `style` attributes or change them: text becomes tokens, rules and declarations, and what is written back reads the same. It knows no property and no
selector: what they mean is for its caller.

```rattle
use snip::{Css, TooLong};

/// The addresses that a sheet refers to with `url()`.
fn addresses(sheet: &str) -> Result<Vec<String>, TooLong> {
    let css = Css::new(sheet)?;
    let mut found = Vec::new();
    for token in css.tokens() {
        if let Some(address) = token.url() {
            found.push(address.into_owned());
        }
    }
    Ok(found)
}

// addresses("a { background: url(sky.png), url('a b.png') }")? is ["sky.png", "a b.png"]
```

- **No text is refused** but one over 512 MiB. CSS recovers from every mistake, and snip does as the standard says. [What was wrong](#problems), and where, can be asked for.
- **Values are lent from the text,** and all places are bytes of it. A token takes 16 bytes.
- **Proved:** every function ends, does not panic, stays in bounds and only allocates, whatever it is given. **Only tested:** that the tokens, rules and declarations are those of the standard. See [What is proved](#what-is-proved).

## More examples

```rattle
// The declarations of a style attribute.
let css = Css::new("color: red; margin: 0 !important")?;
for item in css.contents() {
    if let Item::Declaration(declaration) = item {
        set(&declaration.name(), &declaration.value().closed_text(), declaration.is_important());
    }
}

// What is wrong with a sheet: "3:14: a string that goes on past the end of its line".
let lines = Lines::new(sheet);
for problem in Css::new(sheet)?.problems() {
    let (line, column) = lines.position(problem.at());
    println!("{line}:{column}: {problem}");
}
```

To rename a class, go over the preludes of all rules, at every depth, and leave the rest of the text as it is. A search through all tokens would also find `.old` within a value.

```rattle
use snip::{escape_ident, Css, Item, Kind, TooLong};

fn rename(sheet: &str, old: &str, new: &str) -> Result<String, TooLong> {
    let css = Css::new(sheet)?;
    let (mut out, mut done) = (String::new(), 0);
    let mut open = vec![css.rules()];
    while let Some(mut items) = open.pop() {
        let Some(item) = items.next() else { continue };
        open.push(items);
        let Item::Rule(rule) = item else { continue };
        for name in rule.prelude().tokens().filter(|token| token.kind() == Kind::Ident && token.follows('.')) {
            if name.value().as_ref() == old {
                out.push_str(sheet.get(done..name.start()).unwrap_or(""));
                out.push_str(&escape_ident(new));
                done = name.end();
            }
        }
        if let Some(block) = rule.block() {
            open.push(block.contents());
        }
    }
    out.push_str(sheet.get(done..).unwrap_or(""));
    Ok(out)
}
```

## Interface

```rattle
pub struct Css;
impl Css {
    pub fn new(text: &str) -> Result<Css, TooLong>;
    pub fn from_string(text: String) -> Result<Css, TooLong>;
    pub fn text(&self) -> &str;
    pub fn tokens(&self) -> Tokens<'_>;
    pub fn values(&self) -> Values<'_>;
    pub fn len(&self) -> usize;
    pub fn get(&self, index: usize) -> Option<Token<'_>>;
    pub fn between(&self, start: usize, end: usize) -> Values<'_>;
    pub fn rules(&self) -> Items<'_>;
    pub fn contents(&self) -> Items<'_>;
    pub fn declarations(&self) -> Items<'_>;
    pub fn rule(&self) -> Result<Rule<'_>, Problem>;
    pub fn declaration(&self) -> Result<Declaration<'_>, Problem>;
    pub fn value(&self) -> Result<Token<'_>, Problem>;
    pub fn problems(&self) -> Problems<'_>;
}

pub struct Items<'c>;                      // Iterator of Item<'c>, Clone, Copy
impl Items<'_> { pub fn not_valid(&mut self); }
pub enum Item<'c> { Rule(Rule<'c>), Declaration(Declaration<'c>), Dropped(Problem) }

pub struct Rule<'c>;                       // Clone, Copy
impl<'c> Rule<'c> {
    pub fn at_name(self) -> Option<Cow<'c, str>>;
    pub fn is_at(self, name: &str) -> bool;
    pub fn prelude(self) -> Values<'c>;
    pub fn block(self) -> Option<Values<'c>>;
    pub fn range(self) -> (usize, usize);
}

pub struct Declaration<'c>;                // Clone, Copy
impl<'c> Declaration<'c> {
    pub fn name(self) -> Cow<'c, str>;
    pub fn is(self, name: &str) -> bool;
    pub fn value(self) -> Values<'c>;
    pub fn is_important(self) -> bool;
    pub fn is_custom(self) -> bool;
    pub fn range(self) -> (usize, usize);
}

pub struct Values<'c>;                     // Clone, Copy
impl<'c> Values<'c> {
    pub fn iter(self) -> Parts<'c>;
    pub fn tokens(self) -> Tokens<'c>;
    pub fn is_empty(self) -> bool;
    pub fn indices(self) -> (usize, usize);
    pub fn range(self) -> (usize, usize);
    pub fn text(self) -> &'c str;
    pub fn closed_text(self) -> Cow<'c, str>;
    pub fn trimmed(self) -> Values<'c>;
    pub fn split_commas(self) -> Vec<Values<'c>>;
    pub fn is_declaration_value(self) -> bool;
    pub fn contents(self) -> Items<'c>;
}

pub struct Token<'c>;                      // Clone, Copy
impl<'c> Token<'c> {
    pub fn kind(self) -> Kind;
    pub fn index(self) -> usize;
    pub fn start(self) -> usize;
    pub fn end(self) -> usize;
    pub fn text(self) -> &'c str;
    pub fn closed_text(self) -> Cow<'c, str>;
    pub fn whole(self) -> Values<'c>;
    pub fn value(self) -> Cow<'c, str>;
    pub fn is_ident(self, name: &str) -> bool;
    pub fn is_function(self, name: &str) -> bool;
    pub fn is_delim(self, c: char) -> bool;
    pub fn follows(self, c: char) -> bool;
    pub fn is_id(self) -> bool;
    pub fn number(self) -> Option<Number<'c>>;
    pub fn unit(self) -> Option<Cow<'c, str>>;
    pub fn url(self) -> Option<Cow<'c, str>>;
    pub fn block(self) -> Option<Values<'c>>;
}
pub enum Kind {                            // Clone, Copy, Debug, PartialEq, Eq
    Ident, Function, AtKeyword, Hash, String, BadString, Url, BadUrl, Delim, Number, Percentage, Dimension, Whitespace, Cdo, Cdc,
    Colon, Semicolon, Comma, OpenSquare, CloseSquare, OpenParen, CloseParen, OpenCurly, CloseCurly,
}
pub struct Tokens<'c>;                     // Iterator of Token<'c>, Clone, Copy
pub struct Parts<'c>;                      // Iterator of Token<'c>, Clone, Copy

pub struct Number<'c>;                     // Clone, Copy, Debug, PartialEq, Eq
impl<'c> Number<'c> {
    pub fn text(self) -> &'c str;
    pub fn is_integer(self) -> bool;
    pub fn has_sign(self) -> bool;
    pub fn value(self) -> f64;
    pub fn integer(self) -> Option<i64>;
}

pub struct Problems<'c>;                   // Iterator of Problem, Clone, Copy
pub struct Problem;                        // Clone, Copy, Debug, PartialEq, Eq, Display, std::error::Error
impl Problem {
    pub fn kind(self) -> ProblemKind;
    pub fn at(self) -> usize;
    pub fn range(self) -> (usize, usize);
}
pub enum ProblemKind { /* see Problems */ }
pub struct TooLong;                        // Clone, Copy, Debug, PartialEq, Eq, Display, std::error::Error
pub const MAX_LENGTH: usize = 536_870_912;

pub struct Lines<'t>;
impl<'t> Lines<'t> {
    pub fn new(text: &'t str) -> Lines<'t>;
    pub fn position(&self, at: usize) -> (usize, usize);
}

pub struct Writer;
impl Writer {
    pub fn new() -> Writer;
    pub fn push(&mut self, token: Token<'_>);
    pub fn push_values(&mut self, values: Values<'_>);
    pub fn push_text(&mut self, text: &str) -> Result<(), TooLong>;
    pub fn push_ident(&mut self, name: &str);
    pub fn push_string(&mut self, text: &str);
    pub fn finish(self) -> String;
}
pub fn escape_ident(name: &str) -> String;
pub fn escape_string(text: &str) -> String;

pub fn nth(values: Values<'_>) -> Option<(i32, i32)>;
pub fn unicode_ranges(text: &str) -> Option<Vec<(u32, u32)>>;
pub fn charset(bytes: &[u8]) -> Option<&str>;
```

## Reading

**One text can be read as several things.** `Css::new` finds the tokens and which bracket closes which. The rest is a walk over them, which starts when you ask for it:

| The text is | Ask for |
|---|---|
| A style sheet | `rules` |
| What is in a block, or a `style` attribute | `contents`: declarations and rules |
| A list of declarations that can hold no rules, as CSSOM reads `cssText` | `declarations` |
| One rule, one declaration without its semicolon, or one component value | `rule`, `declaration`, `value` |
| Anything else, such as a selector or a property's value | `values` |

- **A component value** is a token, or a function or a block in `()`, `[]` or `{}` with all that is in it. `Values::iter` gives one after another; that of a block is its opening token, and `Token::block` has the rest. `Values::tokens` gives all tokens at every
  depth, with the closing ones.
- **Rules in rules:** `rule.block()` is values, and their `contents` are its declarations and rules. snip does not go down by itself, and never calls itself. If your program does, count the levels, since a sheet may have
  millions.
- **Places:** each token has a number, `Token::index`, and `Values::indices` are two of them. A program that parses values itself, forward and back, can keep those: `Css::get` and `Css::between` give the token and the values again. The number
  after a component value is `token.whole().indices().1`.
- **`value`** has escapes read: that of `\6f ld` is `old`. **`text`** is what was written.
- **Names:** `is_ident`, `is_function`, `is` and `is_at` take capitals for small letters, as CSS does for its own words. Classes and custom properties are not so: compare their `value`.
- **`text` may have comments in it.** They are given in no other way.
- **A stray `}` ends `contents`:** those of `a:b}c:d` are the declaration `a` and no more, as the standard has it, and no `Dropped` tells of the rest. `Css::problems` has the `}` as an `UnopenedBlock`. It can only be in a text that is not itself from a block, such as a
  `style` attribute.
- **A byte order mark** is read as a character of the first name. Take it off first.

### Which declarations are valid

`a:hover {}` and `color: red` begin alike, so the standard reads a declaration first, and if that is not valid the same text again as a rule. Whether a property is known and takes its value, only the caller can say:

```rattle
let mut items = block.contents();
while let Some(item) = items.next() {
    match item {
        Item::Declaration(declaration) if !is_known(declaration) => items.not_valid(),
        Item::Declaration(declaration) => add(declaration),
        Item::Rule(rule) => nest(rule),
        Item::Dropped(_) => {}
    }
}
```

- **`not_valid`** says that the declaration just given is none, and the next item is what the standard reads there instead: a rule, or something `Dropped`. Without it, all that looks like a declaration is one. That matters only for one whose value is
  a single `{}` block: every other is dropped either way.
- Before the first item, after anything but a declaration, a second time, and in a walk by `declarations`, it does nothing. A walk ends however often it is called. To prove that of your own loop, take
  `specs.items_left items` as its measure.
- **`is_declaration_value`** is the rule that holds for every property: no broken string or address and no bracket too many at any depth, no `!` or `;` outside of brackets, and not nothing. snip hands values on that break it, as the standard does.

### Numbers

`Number::text` is the number as it was written, so no digit is lost. `value` is the nearest `f64`, and always finite: `1e999` is `f64::MAX`, `-1e999` is `f64::MIN`. `integer` is there if there is neither a point nor an exponent and an `i64` has it.

### Small notations

- **`nth`** reads the `An+B` of `:nth-child()` into A and B: `odd` is (2, 1), `-n+3` is (-1, 3), `5` is (0, 5). Comments and white space may stand between its tokens, but for a `+` at the start. Numbers beyond an `i32` are its largest or smallest.
- **`unicode_ranges`** reads a `unicode-range` descriptor. It takes text, since `U+1e3` is not the tokens that it seems to be. Comments may stand beside commas and white space, and within a range where its
  grammar has two tokens.
- **`charset`** gives the encoding that a sheet's bytes name by `@charset "…";`. To choose one, take the first of these that there is: a byte order mark, the `charset` of the HTTP header, `charset`, the encoding of the document that refers to
  the sheet, UTF-8. snip decodes nothing.

## Problems

Two things tell what was wrong. `Css::problems` has what concerns tokens and brackets, in order:

| `ProblemKind` | When |
|---|---|
| `UnclosedComment`, `UnclosedString`, `UnclosedUrl` | The text ends within it. A `\` as the last character of a string or an address is not told of besides |
| `BrokenString` | A string ends with its line |
| `BadUrl` | `url()` without quotes has a quote, a `(`, white space or a control character in the address |
| `BadEscape` | A `\` before a line's end, or at the end of the text, outside of strings and addresses |
| `UnclosedBlock`, `UnopenedBlock` | A bracket without the other one |

`Item::Dropped` is what a walk leaves out on its way, but for what is [after a stray `}`](#reading), and `rule`, `declaration` and `value` have the same as errors:

| `ProblemKind` | When |
|---|---|
| `MissingBlock` | A sheet ends within what could only be a rule |
| `NotADeclaration` | Something in a block is neither a declaration nor a rule |
| `RuleLikeCustomProperty` | A rule begins with a name with `--` and a colon, which the standard allows nowhere |
| `Empty`, `Extra` | There is nothing; there is more than the one thing asked for |

A `Problem` holds nothing of the text. `Lines` tells the line and column of any place, from 1, a column in characters.

## Writing

- **To change a sheet a little,** copy its text and put the new parts between, as in the example above.
- **To put one together,** use a `Writer`. It sets an empty comment between two parts that would otherwise be read as one token, as the standard's table says: `a` and `b` become `a/**/b`.
- **`push`** adds one token, for a block or a function the opening one alone. `push_values(token.whole())` adds all of it. **`push_text`** adds CSS that you have as text. Brackets that it leaves open stay so, and a later text can close them.
- **`escape_ident`** writes any name as an identifier, but for `""`: no identifier is empty, so it gives `""`, which is none. `-` becomes `\-`, and `1a` becomes `\31 a`. Characters that names may no longer have, such as U+00D7, get a `\` too,
  which CSSOM's own rule leaves out.
- **`closed_text`** is `text` with whatever the end of the sheet left open closed: `f("a` becomes `f("a")`. Use it for anything that you write something behind. It cannot mend a `BrokenString` or a lone `\`; a `Writer` ends the line after those.
- **Not every list of tokens can be written.** The function `url(` followed by anything but a string has no text of its own, and reading never gives one.

## Limits

- **Length:** `MAX_LENGTH`, 512 MiB, since places are kept in 32 bits. There is no limit on depth.
- **Time** grows as the text does, also for one that is made to be slow. `conformance/` times 37 kinds: blocks, functions and declarations in each other to any depth, thousands of rules in `@media`, strings and comments without an end, escapes and more.
- **Memory:** the text, and a list with 16 bytes for each token. The list doubles when it is full, so up to 32 bytes for each may be set aside, and 48 for a moment while it grows. An open bracket takes 12 bytes more on the same terms.
  In use on Linux, where what is set aside and not yet written to does not count, with the text: 3 to 7 times the text for five sheets in use, 17 times for `;;;…` and 30 times for `(((…`, each measured at 2²⁰ tokens and at one more.
- **`Lines`** takes 8 bytes for each line and for each 1,024 bytes of text, in lists that double too.
- **Speed:** 1 MB of such a sheet is read in 4 to 5 ms on one ordinary machine.

These cost what they look at, each time:

| Function | Time |
|---|---|
| `value`, `is_ident` and the like, `url` | The token's length if it has an escape or is a `Url`; else they are cheap |
| `Number::value`, `Number::integer` | The number's length |
| `split_commas`, `trimmed`, `is_declaration_value`, `nth` | One step for each component value, whatever is in it. So they are cheap at each level of a deep sheet |
| `closed_text` | Nothing, unless they reach to the end of a text that leaves something open. Then all of their text: **asked at each level of a deep sheet that is not closed, that is its length times its depth** |
| `Values::tokens` | All tokens at every depth: the same holds |
| `Items::next` | The prelude or the value that it gives, at most twice, and not what is in its blocks |
| `Lines::position` | At most two times 1,024 bytes |
| `unicode_ranges` | Its text up to the first character that no range has, so it is cheap for a value that is a block |
| `push_text`, `escape_ident`, `escape_string` | Their text |
| `text`, `range`, `block`, `whole`, `prelude` | The same for any text |

## What is proved

`rack build` checks these claims, with Rattle toolchain 0.27.376.

- **Total:** every function, the `Display` of errors among them, ends, does not panic and stays in bounds, whatever it is given, and does nothing beside its result but allocate. Allocation can still fail when memory runs out.
- **Walks end:** each item leaves less to read, and `not_valid` never leaves more.

**Only tested:**

- That tokens, rules and declarations are those of the standard. `conformance/` runs the cases of [css-parsing-tests](https://github.com/SimonSapin/css-parsing-tests) at `203ce36b` and three lists of
  [web-platform-tests](https://github.com/web-platform-tests/wpt) at `6b199f22`:

  | Cases | Run | Left out or changed |
  |---|---|---|
  | Component values | 51 of 60 | 9 have `unicode-range` as a token of its own in any text. **The standard has moved:** it is read only in that descriptor, by `unicode_ranges`. For 1, U+0080 and U+0081 were in names and are no more |
  | Rules, declarations, sheets | 89 | For 7 the standard has moved: a declaration by itself has no semicolon (2), a list of declarations has no rules with an `@` (3), and lists of rules are read as sheets are, without `<!--` and `-->` (2) |
  | An+B | 128 | |
  | Sheets as bytes | 28 for the encoding, 17 of them for the rules too | The other 11 are in encodings that snip does not decode |
  | `urange-parsing`, `anb-parsing`, `serialize-consecutive-tokens` | 94, 67 and 65 | |

  The cases were written for the draft of 2021, which kept white space at the ends of a declaration's value: that is not compared. Their files for colors are not used. The other pages of web-platform-tests on CSS syntax need a browser.
- That what is written is read as the same tokens: for all pairs of 47 pieces that have every kind of token but white space among them, and for random texts, white space and all, with tokens left out so that others come to
  stand side by side. **White space beside white space becomes one token,** which the standard allows, and a line's end is added where a broken string or a lone `\` needs one.
- That time grows as said above.

`tools/mutants.sh` breaks snip in 132 places, one at a time, and a test fails for each.

Rattle is experimental research software: a proof is checked by that toolchain, under the assumptions that the toolchain's proof report
states. A program built with proofs off has only the tests.

## Standard

[CSS Syntax Module Level 3](https://drafts.csswg.org/css-syntax/), the editor's draft in [csswg-drafts](https://github.com/w3c/csswg-drafts) at `fbcb8f4a4c3f7dbd37fece6253854d61ec59d34a`, after the Candidate Recommendation Draft of 1 October 2026. Where it differs:

- The limit on length.
- U+0000 and the ends of lines stay as they are in `text`, and are read as what the standard replaces them with before it begins.
- Whether a rule is valid is for the caller too. The standard drops one that is not at the same place.
- `unicode-range` is a declaration like others until its text is given to `unicode_ranges`.
- A `Writer` sets a comment in three cases that the standard's table does not have: `<` before `!`, `--` before `>`, and white space after an escape by number, which would swallow it; and it ends the line after a broken string.

## What it does not do

- **Selectors, properties and their values, media queries, the cascade, colors.** snip gives their tokens.
- **Making a sheet safe.** What it reads can still load addresses and cover a page. It is a base for such a filter, not one. `escape_string` and `escape_ident` make CSS and not HTML: a string with `</style>` in it still ends a
  `style` element.
- **Making a sheet smaller or prettier,** giving comments, decoding bytes, reading in pieces.

## Licence

Apache-2.0. The can has nothing else in it. In the repository, `conformance/css-parsing-tests` is in the public domain (CC0), and `conformance/wpt` is under the 3-Clause BSD License; both have their licences beside them.
