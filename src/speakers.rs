//! Experimental: tells the voices of the system track apart with Sortformer.
use crate::{Result, Row, RATE};
use std::{
    collections::HashMap,
    fs::{self, File},
    io::{Read, Seek, SeekFrom},
    path::Path,
};

/// A stretch of speech in samples, and the voice.
type Turn = (usize, usize, i32);

pub fn turns(model: &Path, track: &mut File, len: usize, cache: &Path) -> Result<Vec<Turn>> {
    if let Ok(text) = fs::read_to_string(cache) {
        return text
            .lines()
            .map(|l| {
                let v: Vec<&str> = l.split(' ').collect();
                match v[..] {
                    [a, b, id] => Ok((a.parse()?, b.parse()?, id.parse()?)),
                    _ => Err("damaged speaker cache".into()),
                }
            })
            .collect();
    }
    let model = transcribe_cpp::Model::load(model)?;
    let mut session = model.diarize_session()?;
    let mut stream = session.stream(&Default::default())?;
    track.seek(SeekFrom::Start(44))?;
    let mut left = len;
    while left > 0 {
        let n = left.min(30 * RATE);
        let mut bytes = vec![0; 2 * n];
        track.read_exact(&mut bytes)?;
        stream.feed(&crate::samples(&bytes))?;
        left -= n;
    }
    let scale = RATE / 1000;
    let found: Vec<Turn> = stream
        .flush()?
        .segments
        .iter()
        .map(|s| {
            (
                s.t0_ms.max(0) as usize * scale,
                s.t1_ms.max(0) as usize * scale,
                s.speaker_id,
            )
        })
        .collect();
    let text: String = found
        .iter()
        .map(|t| format!("{} {} {}\n", t.0, t.1, t.2))
        .collect();
    crate::atomic(cache, &text)?;
    Ok(found)
}
fn voice(at: usize, end: usize, turns: &[Turn]) -> Option<i32> {
    let mut sum: HashMap<i32, usize> = HashMap::new();
    for t in turns {
        let both = end.min(t.1).saturating_sub(at.max(t.0));
        if both > 0 {
            *sum.entry(t.2).or_default() += both
        }
    }
    // Lowest number wins a tie, so that a repeat gives the same text.
    let best = sum
        .into_iter()
        .max_by_key(|(id, n)| (*n, -id))
        .map(|(id, _)| id);
    best.or_else(|| {
        turns
            .iter()
            .map(|t| (t.0.saturating_sub(end).max(at.saturating_sub(t.1)), t.2))
            .min()
            .filter(|t| t.0 < RATE)
            .map(|t| t.1)
    })
}
/// Splits phrases where the voice changes. The number is None when the voice is
/// unclear, was barely heard, or there is only one.
pub fn assign(rows: Vec<Row>, turns: &[Turn]) -> Vec<(Row, Option<usize>)> {
    let mut parts: Vec<(Row, Option<i32>)> = vec![];
    for row in rows {
        let mut runs: Vec<(Row, Option<i32>)> = vec![];
        for (i, word) in row.iter().enumerate() {
            let limit = word.0 + RATE * 3 / 5;
            let end = row
                .get(i + 1)
                .map_or(limit, |w| w.0.clamp(word.0 + 1, limit));
            let id = voice(word.0, end, turns);
            match runs.last_mut() {
                Some(r) if r.1 == id => r.0.push(word.clone()),
                _ => runs.push((vec![word.clone()], id)),
            }
        }
        // One or two words between turns are usually an inexact border.
        while runs.len() > 1 {
            let Some(i) = runs.iter().position(|r| r.0.len() < 3) else {
                break;
            };
            let into = if i == 0 { 1 } else { i - 1 };
            let id = runs[into].1;
            let (a, b) = (i.min(into), i.max(into));
            let tail = runs.remove(b).0;
            runs[a].0.extend(tail);
            runs[a].1 = id;
        }
        parts.extend(runs);
    }
    let mut words: HashMap<i32, usize> = HashMap::new();
    for (row, id) in &parts {
        if let Some(id) = id {
            *words.entry(*id).or_default() += row.len()
        }
    }
    let mut order = vec![];
    for id in parts.iter().filter_map(|p| p.1) {
        if words[&id] >= 5 && !order.contains(&id) {
            order.push(id)
        }
    }
    let alone = order.len() < 2;
    parts
        .into_iter()
        .map(|(row, id)| {
            let n = id.and_then(|id| order.iter().position(|o| *o == id));
            (row, n.filter(|_| !alone).map(|n| n + 1))
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    fn row(at: usize, n: usize) -> Row {
        (0..n)
            .map(|i| ((at * 2 + i) * RATE / 2, format!("w{i}")))
            .collect()
    }
    fn shape(rows: Vec<Row>, turns: &[Turn]) -> Vec<(usize, Option<usize>)> {
        assign(rows, turns)
            .into_iter()
            .map(|(r, n)| (r.len(), n))
            .collect()
    }
    #[test]
    fn voices() {
        let s = RATE;
        let turns = [(0, 5 * s, 3), (5 * s, 10 * s, 1), (20 * s, 21 * s, 2)];
        // Numbers follow the order of speaking. A phrase is split at the change.
        assert_eq!(
            shape(vec![row(0, 6), row(3, 10), row(20, 2), row(40, 2)], &turns),
            [
                (6, Some(1)),
                (4, Some(1)),
                (6, Some(2)),
                (2, None),
                (2, None)
            ]
        );
        // A border inside a phrase that is off by one word does not split it.
        assert_eq!(
            shape(vec![row(0, 11), row(6, 6)], &turns),
            [(11, Some(1)), (6, Some(2))]
        );
        assert_eq!(shape(vec![row(0, 6)], &turns), [(6, None)]);
        assert_eq!(shape(vec![row(0, 6)], &[]), [(6, None)]);
    }
}
