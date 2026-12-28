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
// Words that change the meaning of a phrase: negations, numbers, dates and names. The key
// is what has to agree on both tracks, so "пятницу" and "пятницы" are the same day.
fn key(word: &str, starts: bool) -> Option<String> {
    let raw = word.to_lowercase().replace('ё', "е").replace('’', "'");
    if raw.contains(|c: char| c.is_ascii_digit()) {
        let sign = |c: char| !c.is_alphanumeric() && c != '-' && c != '−' && c != '+';
        let end = |c: char| !c.is_alphanumeric() && c != '%';
        let number = raw.trim_start_matches(sign).trim_end_matches(end);
        return Some(number.replace('−', "-"));
    }
    let w: String = raw.chars().filter(|c| c.is_alphanumeric()).collect();
    const EXACT: &[&str] = &[
        "не", "нет", "ни", "без", "нельзя", "никогда", "никто", "никого", "ничего", "никак",
        "против", "кроме", "до", "после", "раньше", "позже", "вчера", "сегодня", "завтра",
        "послезавтра", "два", "две", "двух", "три", "трех", "сто", "no", "not", "never", "none",
        "nothing", "nobody", "without", "cannot", "against", "except", "before", "after",
        "earlier", "later", "yesterday", "today", "tomorrow", "one", "two", "three", "four",
        "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "twenty", "thirty",
        "forty", "fifty", "hundred", "thousand", "million",
    ];
    if raw.contains("n't") || EXACT.contains(&w.as_str()) {
        return Some(w);
    }
    const FORMS: &[(&str, &[&str])] = &[
        ("среда", &["среда", "среду", "среды", "среде"]),
        ("май", &["май", "мая", "мае"]),
        ("один", &["один", "одна", "одно", "одну", "одного", "одной"]),
    ];
    if let Some((k, _)) = FORMS.iter().find(|(_, forms)| forms.contains(&w.as_str())) {
        return Some((*k).into());
    }
    const STEMS: &[&str] = &[
        "понедельник", "вторник", "четверг", "пятниц", "суббот", "воскресен", "январ", "феврал",
        "апрел", "июн", "июл", "август", "сентябр", "октябр", "ноябр", "декабр", "четыр", "пятнадцат",
        "пятьдесят", "пять", "шест", "семь", "восем", "девят", "десят", "двадцат", "тридцат",
        "сорок", "полтор", "тысяч", "миллион", "monday", "tuesday", "wednesday", "thursday",
        "friday", "saturday", "sunday", "january", "february", "april", "june", "july", "august",
        "september", "october", "november", "december",
    ];
    if let Some(stem) = STEMS.iter().find(|s| w.starts_with(**s)) {
        return Some((*stem).into());
    }
    // A capital letter inside a sentence is most likely a name.
    (!starts && word.chars().find(|c| c.is_alphanumeric()).is_some_and(char::is_uppercase))
        .then_some(w)
}
struct Word {
    at: usize,
    text: Vec<char>,
    key: Option<String>,
}
impl Word {
    fn differs(&self, other: &Word) -> bool {
        let digit = |w: &Word| w.text.iter().any(char::is_ascii_digit);
        self.key != other.key && (self.text != other.text || digit(self))
    }
}
fn words(row: &Row) -> Vec<Word> {
    let mut starts = true;
    row.iter()
        .map(|(at, word)| {
            let key = key(word, starts);
            starts = word.ends_with(['.', '!', '?', '…']);
            Word { at: *at, text: plain(word), key }
        })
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
fn repeated(row: &[Word], system: &[Word]) -> Vec<Option<usize>> {
    let n = row.len();
    let (first, last) = (row[0].at, row[n - 1].at);
    let near: Vec<_> = system
        .iter()
        .enumerate()
        .filter(|(_, w)| w.at + NEAR >= first && w.at <= last + NEAR)
        .collect();
    let m = near.len();
    let hit = |i: usize, j: usize| {
        row[i].at.abs_diff(near[j].1.at) <= NEAR && same(&row[i].text, &near[j].1.text)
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
    let mut pairs = vec![None; n];
    let (mut i, mut j) = (0, 0);
    while i < n && j < m {
        if hit(i, j) {
            pairs[i] = Some(near[j].0);
            i += 1;
            j += 1;
        } else if best[i + 1][j] >= best[i][j + 1] {
            i += 1
        } else {
            j += 1
        }
    }
    pairs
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
    let heard: Vec<_> = system.iter().flat_map(words).collect();
    let spoken: Vec<_> = mic.iter().map(words).collect();
    let pairs: Vec<_> = spoken.iter().map(|r| repeated(r, &heard)).collect();
    let flags: Vec<Vec<bool>> = pairs
        .iter()
        .map(|p| p.iter().map(Option::is_some).collect())
        .collect();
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
    let mut matched = vec![false; heard.len()];
    pairs.iter().flatten().flatten().for_each(|&j| matched[j] = true);
    // "I do not agree" over "I agree" is an answer, even though most words match. Any
    // difference in a word that matters keeps the whole phrase.
    let answers = |row: &[Word], pairs: &[Option<usize>]| {
        let (Some(first), Some(last)) = (row.first(), row.last()) else {
            return false;
        };
        let own = row.iter().zip(pairs).any(|(w, p)| match p {
            Some(j) => w.differs(&heard[*j]),
            None => w.key.is_some(),
        });
        // The same the other way round: the other side said "not", the microphone did not.
        // Names are left out here, they are often just misheard.
        let missing = heard.iter().zip(&matched).any(|(w, m)| {
            !m && w.at + RATE / 2 >= first.at
                && w.at <= last.at + RATE / 2
                && w.key.as_ref().is_some_and(|k| key(k, true).is_some())
        });
        own || missing
    };
    // Two people can say "yes" together. A short echo has to be exact and simultaneous.
    let short = |row: &[Word], pairs: &[Option<usize>]| {
        row.iter().zip(pairs).all(|(w, p)| {
            p.is_some_and(|j| w.text == heard[j].text && w.at.abs_diff(heard[j].at) <= NEAR / 3)
        })
    };
    let (mut kept, mut removed) = (vec![], vec![]);
    for (((row, f), w), p) in mic.into_iter().zip(flags).zip(&spoken).zip(&pairs) {
        let own = f.split(|x| *x).map(<[bool]>::len).max().unwrap_or(0);
        let gone = if f.len() < 4 { short(w, p) } else { mostly(&f) && own < 4 };
        if gone {
            if answers(w, p) { &mut kept } else { &mut removed }.push(row);
            continue;
        }
        // One phrase can hold both an echo and an answer to it.
        let mut start = lead(f.iter().copied());
        let mut end = (row.len() - lead(f.iter().rev().copied())).max(start);
        if answers(&w[..start], &p[..start]) {
            start = 0
        }
        if answers(&w[end..], &p[end..]) {
            end = row.len()
        }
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
    #[test]
    fn answers_stay() {
        let pairs = [
            ("Я согласен на пятницу", "Я не согласен на пятницу"),
            ("Я не согласен на пятницу", "Я согласен на пятницу"),
            ("Не готов этот новый релиз", "Готов этот новый релиз"),
            ("Отправьте 150 файлов сегодня вечером", "Отправьте 151 файлов сегодня вечером"),
            ("Поставьте лимит 15 процентов", "Поставьте лимит 1.5 процентов"),
            ("Поставьте значение 10 процентов", "Поставьте значение -10 процентов"),
            ("Нужно пять новых серверов", "Нужно шесть новых серверов"),
            ("Попросите Анну закончить отчёт", "Попросите Аллу закончить отчёт"),
            ("Релиз будет готов в среду", "Релиз будет готов в четверг"),
            ("Этот код уже в релизе", "Этот код уже не в релизе"),
            ("We can ship it today", "We can't ship it today"),
            ("We should ship it before Monday", "We should ship it after Monday"),
        ];
        for (other, me) in pairs {
            let mut sys = system();
            sys.push(row(30., other));
            let mut mic = system()[..3].to_vec();
            mic.push(row(30.1, me));
            let (kept, removed) = split(mic, &sys);
            assert_eq!(text(&kept), [me], "{other}");
            assert_eq!(removed.len(), 3, "{other}");
        }
    }
    #[test]
    fn echo_with_dates_goes() {
        let same = "Мы не успеем к 15 марта, Анна вернётся в среду.";
        let mut sys = system();
        sys.push(row(30., same));
        let mut mic = system()[..3].to_vec();
        mic.push(row(30.2, "мы не успеем к 15 марта Анна вернется в среду"));
        let (kept, removed) = split(mic, &sys);
        assert_eq!((kept.len(), removed.len()), (0, 4));
    }
    #[test]
    fn short_answers_stay() {
        let mut sys = system();
        sys.extend([row(30., "Согласен."), row(34., "Хорошо.")]);
        let mut mic = system()[..3].to_vec();
        mic.extend([row(30.8, "Согласен."), row(34.1, "Хорошо.")]);
        assert_eq!(text(&split(mic, &sys).0), ["Согласен."]);
    }
}
