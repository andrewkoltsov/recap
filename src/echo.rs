//! Without headphones the microphone also hears the Mac. Remove those repeats from the
//! text. The audio is never changed, and words found only in the microphone stay.
use crate::{Row, RATE};

// Both tracks share one clock, so an echo is almost simultaneous. Someone repeating a
// phrase as an answer comes later than this.
const NEAR: usize = RATE * 6 / 5;

fn plain(word: &str) -> Vec<char> {
    word.to_lowercase()
        .replace('ё', "е")
        .chars()
        .filter(|c| c.is_alphanumeric())
        .collect()
}
// The two tracks are recognised separately, so allow small spelling differences.
fn same(a: &[char], b: &[char]) -> bool {
    if a == b {
        return !a.is_empty();
    }
    let allowed = a.len().min(b.len()) / 4;
    if a.len().abs_diff(b.len()) > allowed {
        return false;
    }
    let mut line: Vec<usize> = (0..=b.len()).collect();
    for (i, x) in a.iter().enumerate() {
        let mut corner = line[0];
        line[0] = i + 1;
        for (j, y) in b.iter().enumerate() {
            let next = (corner + usize::from(x != y)).min(line[j].min(line[j + 1]) + 1);
            corner = line[j + 1];
            line[j + 1] = next;
        }
    }
    line[b.len()] <= allowed
}
// Longest common sequence of words that also sound at the same moment.
fn repeated(row: &Row, system: &[(usize, Vec<char>)]) -> Vec<bool> {
    let n = row.len();
    let (first, last) = (row[0].0, row[n - 1].0);
    let near: Vec<_> = system
        .iter()
        .filter(|w| w.0 + NEAR >= first && w.0 <= last + NEAR)
        .collect();
    let m = near.len();
    let words: Vec<_> = row.iter().map(|w| plain(&w.1)).collect();
    let hit = |i: usize, j: usize| {
        row[i].0.abs_diff(near[j].0) <= NEAR && same(&words[i], &near[j].1)
    };
    let mut best = vec![vec![0u32; m + 1]; n + 1];
    for i in (0..n).rev() {
        for j in (0..m).rev() {
            best[i][j] = if hit(i, j) {
                best[i + 1][j + 1] + 1
            } else {
                best[i + 1][j].max(best[i][j + 1])
            };
        }
    }
    let mut flags = vec![false; n];
    let (mut i, mut j) = (0, 0);
    while i < n && j < m {
        if hit(i, j) {
            flags[i] = true;
            i += 1;
            j += 1;
        } else if best[i + 1][j] >= best[i][j + 1] {
            i += 1
        } else {
            j += 1
        }
    }
    flags
}
fn count(flags: &[bool]) -> usize {
    flags.iter().filter(|f| **f).count()
}
fn mostly(flags: &[bool]) -> bool {
    count(flags) * 5 >= flags.len() * 3
}
// Length of the echo at the start of a phrase that continues with other words.
fn lead(flags: impl Iterator<Item = bool>) -> usize {
    let (mut hits, mut end) = (0, 0);
    for (i, f) in flags.enumerate() {
        hits += usize::from(f);
        if f && i >= 2 && hits * 4 >= (i + 1) * 3 {
            end = i + 1
        }
    }
    end
}
/// Returns what the microphone adds and what was removed.
pub fn split(mic: Vec<Row>, system: &[Row]) -> (Vec<Row>, Vec<Row>) {
    let heard: Vec<_> = system
        .iter()
        .flatten()
        .map(|w| (w.0, plain(&w.1)))
        .collect();
    let flags: Vec<_> = mic.iter().map(|r| repeated(r, &heard)).collect();
    // With headphones there is no echo and nothing may be touched. Judge by phrases
    // long enough not to match by chance.
    let long = flags.iter().filter(|f| f.len() >= 4).count();
    let echo = flags
        .iter()
        .filter(|f| f.len() >= 4 && (mostly(f) || lead(f.iter().copied()) >= 4))
        .count();
    if echo < 3 || echo * 5 < long {
        return (mic, vec![]);
    }
    let (mut kept, mut removed) = (vec![], vec![]);
    for (row, f) in mic.into_iter().zip(flags) {
        let own = f.split(|x| *x).map(<[bool]>::len).max().unwrap_or(0);
        let gone = if f.len() < 4 { count(&f) == f.len() } else { mostly(&f) && own < 4 };
        if gone {
            removed.push(row);
            continue;
        }
        // One phrase can hold both an echo and an answer to it.
        let start = lead(f.iter().copied());
        let end = (row.len() - lead(f.iter().rev().copied())).max(start);
        for (part, echo) in [
            (&row[..start], true),
            (&row[start..end], false),
            (&row[end..], true),
        ] {
            if !part.is_empty() {
                if echo { &mut removed } else { &mut kept }.push(part.to_vec())
            }
        }
    }
    (kept, removed)
}

#[cfg(test)]
mod tests {
    use super::*;
    fn row(at: f32, text: &str) -> Row {
        text.split(' ')
            .enumerate()
            .map(|(i, w)| (((at + i as f32 * 0.3) * RATE as f32) as usize, w.to_owned()))
            .collect()
    }
    fn text(rows: &[Row]) -> Vec<String> {
        rows.iter().map(|r| crate::phrase(r)).collect()
    }
    fn system() -> Vec<Row> {
        vec![
            row(0., "Давайте перенесём релиз на следующую неделю."),
            row(4., "Отчёт будет готов к пятнице, пришлю всем."),
            row(8., "Кто отвечает за тестирование новой версии?"),
            row(12., "Всё, дальше."),
        ]
    }
    #[test]
    fn echo_goes() {
        let mic = vec![
            row(0.2, "Давайте перенесем релиз на следущую неделю"),
            row(4.3, "Отчет будет готов к пятницы пришлю всем"),
            row(8.1, "Кто отвечает за тестирование новой версии"),
            row(12.1, "Все дальше"),
        ];
        let (kept, removed) = split(mic, &system());
        assert_eq!((kept.len(), removed.len()), (0, 4));
    }
    #[test]
    fn own_words_stay() {
        let mic = vec![
            row(0.2, "Давайте перенесём релиз на следующую неделю"),
            row(2.6, "Да, согласен."),
            row(4.2, "Отчёт будет готов к пятнице, пришлю всем. Нет, мне нужен он в среду"),
            row(8.1, "Кто отвечает за тестирование новой версии"),
            // The same words later are an answer, not an echo.
            row(11., "Отвечает за тестирование новой версии Анна"),
            // Spoken over the other side.
            row(12., "Подождите, у меня есть вопрос"),
        ];
        let (kept, _) = split(mic, &system());
        assert_eq!(
            text(&kept),
            [
                "Да, согласен.",
                "Нет, мне нужен он в среду",
                "Отвечает за тестирование новой версии Анна",
                "Подождите, у меня есть вопрос"
            ]
        );
    }
    #[test]
    fn headphones() {
        let mic = vec![
            row(0.2, "Давайте перенесём релиз на следующую неделю"),
            row(4., "Мне кажется, это слишком рано для нас"),
            row(12., "Всё, дальше."),
        ];
        let (kept, removed) = split(mic.clone(), &system());
        assert!(kept == mic && removed.is_empty());
    }
}
