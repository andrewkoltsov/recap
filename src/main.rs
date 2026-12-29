//! Recap's offline worker. Only the two PCM tracks in the supplied session are read.
use std::{
    env,
    fs::{self, File, OpenOptions},
    io::{Read, Seek, SeekFrom, Write},
    os::unix::{
        fs::{symlink, OpenOptionsExt},
        io::AsRawFd,
    },
    path::{Path, PathBuf},
};
mod echo;
mod speakers;

type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
const RATE: usize = 16000;
/// A phrase: the start of each word in samples, and the word.
type Row = Vec<(usize, String)>;
fn phrase(row: &Row) -> String {
    let words: Vec<&str> = row.iter().map(|w| w.1.as_str()).collect();
    words.join(" ")
}
fn samples(bytes: &[u8]) -> Vec<f32> {
    bytes
        .chunks_exact(2)
        .map(|p| i16::from_le_bytes([p[0], p[1]]) as f32 / 32768.)
        .collect()
}
const WINDOW: usize = 32 * RATE;
// The app snapshots the UI language at job start. Never pass this to ASR.
fn local(en: &'static str, ru: &'static str) -> &'static str {
    if env::var("RECAP_LANGUAGE").as_deref() == Ok("ru") {
        ru
    } else {
        en
    }
}
fn echo_enabled(value: Option<&str>) -> bool {
    value == Some("1")
}
fn labels() -> [&'static str; 2] {
    [
        local("Me · microphone", "Я · микрофон"),
        local("Others · system audio", "Остальные · система"),
    ]
}
extern "C" {
    fn flock(fd: i32, op: i32) -> i32;
}
fn lock(path: &Path) -> Result<File> {
    let f = OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(false)
        .mode(0o600)
        .open(path)?;
    if unsafe { flock(f.as_raw_fd(), 2 | 4) } != 0 {
        return Err(local("Processing is already in progress.", "Уже идёт обработка").into());
    }
    Ok(f)
}
fn atomic(path: &Path, text: &str) -> Result<()> {
    let tmp = path.with_extension("tmp");
    let mut f = OpenOptions::new()
        .create(true)
        .truncate(true)
        .write(true)
        .mode(0o600)
        .open(&tmp)?;
    f.write_all(text.as_bytes())?;
    f.sync_all()?;
    fs::rename(tmp, path)?;
    Ok(())
}
fn stamp(s: usize) -> String {
    format!("{:02}:{:02}:{:02}", s / 3600, (s / 60) % 60, s % 60)
}
// The capture writer reserves 44 bytes. Recover even when its final seek never happened.
fn repair(path: &Path) -> Result<(File, usize)> {
    let mut f = OpenOptions::new().read(true).write(true).open(path)?;
    let bytes = f.metadata()?.len().saturating_sub(44) & !1;
    if bytes > u32::MAX as u64 - 36 {
        return Err(local(
            "Track exceeds the WAV size limit.",
            "Дорожка превышает размер WAV",
        )
        .into());
    }
    let n = bytes as u32;
    let mut h =
        *b"RIFF....WAVEfmt \x10\0\0\0\x01\0\x01\0\x80\x3e\0\0\x00\x7d\0\0\x02\0\x10\0data....";
    h[4..8].copy_from_slice(&(n + 36).to_le_bytes());
    h[40..].copy_from_slice(&n.to_le_bytes());
    f.write_all(&h)?;
    f.sync_all()?;
    Ok((f, n as usize / 2))
}
fn cut(s: &[f32], more: bool) -> usize {
    if !more {
        return s.len();
    }
    // Prefer a quiet 200 ms interval, away from either edge.
    let mut best = f32::INFINITY;
    let mut end = s.len();
    for i in (RATE * 23..s.len() - RATE / 5).step_by(RATE / 20) {
        let energy = s[i..i + RATE / 5].iter().map(|x| x * x).sum::<f32>();
        if energy <= best {
            best = energy;
            end = i + RATE / 10
        }
    }
    end
}
fn discover() -> Option<PathBuf> {
    let root = PathBuf::from(env::var_os("HOME")?).join("Library/Application Support/Recap/Models");
    let choice = fs::read_to_string(root.join("selected")).ok();
    let mut names = ["parakeet-ultra-Q8_0.gguf", "parakeet-tdt-0.6b-v3-Q8_0.gguf"];
    if choice.as_deref() == Some(names[1]) {
        names.reverse()
    }
    names
        .into_iter()
        .map(|name| root.join(name))
        .find(|p| p.is_file())
}
fn decode(engine: &mut transcribe_cpp::Session, samples: &[f32], pos: usize) -> Result<String> {
    let peak = samples.iter().copied().map(f32::abs).fold(0., f32::max);
    if peak < 0.0007 {
        return Ok(String::new());
    }
    let mut audio = vec![0.; RATE / 4];
    let gain = (0.8 / peak).clamp(1., 8.);
    audio.extend(samples.iter().map(|x| x * gain));
    audio.resize(audio.len() + RATE / 4, 0.);
    let result = engine.run(
        &audio,
        &transcribe_cpp::RunOptions {
            timestamps: transcribe_cpp::TimestampKind::Word,
            ..Default::default()
        },
    )?;
    let text = result.text;
    let words = result
        .words
        .into_iter()
        .map(|w| (w.t0_ms as f32 / 1000., w.text));
    let mut rows = String::new();
    let mut start = None;
    let mut prev = 0;
    for (start_time, word) in words {
        let t = pos + ((start_time - 0.25).max(0.) * RATE as f32) as usize;
        let w = word.trim();
        if w.is_empty() {
            continue;
        }
        if start.is_some_and(|p| t >= p + 10 * RATE || t >= prev + RATE * 2) {
            start = None
        }
        if start.is_none() {
            rows.push('\n');
            start = Some(t)
        } else {
            rows.push('\t')
        }
        rows.push_str(&format!("{t}\t{}", w.replace(['\n', '\r', '\t'], " ")));
        prev = t;
        if w.ends_with(['.', '!', '?', '…']) {
            start = None
        }
    }
    if rows.is_empty() && !text.trim().is_empty() {
        rows = format!("\n{pos}\t{}", text.trim().replace(['\n', '\r', '\t'], " "))
    }
    Ok(rows)
}
fn latest(dir: &Path) -> Result<()> {
    let root = dir
        .parent()
        .and_then(Path::parent)
        .ok_or(local("Recap folder not found.", "Нет папки Recap"))?;
    let _guard = OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(false)
        .mode(0o600)
        .open(root.join(".latest.lock"))?;
    if unsafe { flock(_guard.as_raw_fd(), 2) } != 0 {
        return Err(std::io::Error::last_os_error().into());
    }
    let link = root.join("latest.md");
    let id = dir.file_name().unwrap();
    if fs::symlink_metadata(&link).is_ok_and(|m| !m.file_type().is_symlink()) {
        return Ok(());
    }
    if let Ok(old) = fs::read_link(&link) {
        let mut parts = old.components();
        if parts.next() != Some(std::path::Component::Normal("Calls".as_ref()))
            || !matches!(parts.next(), Some(std::path::Component::Normal(id)) if !id.to_string_lossy().starts_with('.'))
            || parts.next() != Some(std::path::Component::Normal("transcript.md".as_ref()))
            || parts.next().is_some()
        {
            return Ok(());
        }
        if link.exists()
            && old
                .parent()
                .and_then(Path::file_name)
                .is_some_and(|o| o > id)
        {
            return Ok(());
        }
    }
    let tmp = root.join(format!(".latest-{}", std::process::id()));
    if tmp.is_symlink() {
        fs::remove_file(&tmp)?
    }
    symlink(Path::new("Calls").join(id).join("transcript.md"), &tmp)?;
    fs::rename(tmp, link)?;
    Ok(())
}
fn process(dir: &Path, model: &Path) -> Result<()> {
    let _guard = lock(&dir.join(".lock"))?;
    let mut tracks = [
        repair(&dir.join("mic.wav"))?,
        repair(&dir.join("system.wav"))?,
    ];
    let total = tracks[0].1 + tracks[1].1;
    let duration = tracks[0].1.max(tracks[1].1);
    if total == 0 {
        return Err(local(
            "No audio data. Check Recap permissions.",
            "Нет аудиоданных. Проверьте разрешения Recap.",
        )
        .into());
    }
    let model_path = if model == Path::new("auto") {
        discover().ok_or(local(
            "Parakeet not found. Install a model from the Models menu in Recap.",
            "Не найдена модель Parakeet. В меню Recap выберите «Модели» и установите модель.",
        ))?
    } else {
        model.to_owned()
    };
    let model = model_path.as_path();
    let name = if model.to_string_lossy().contains("parakeet-ultra") {
        "Parakeet Ultra"
    } else {
        "Parakeet TDT 0.6B v3"
    };
    let mut engine = None;
    // The folder name also marks the format: every word has its own time.
    let cache = dir.join(".parts").join(format!("{name} words"));
    fs::create_dir_all(&cache)?;

    let mut heard: [Vec<Row>; 2] = [vec![], vec![]];
    let mut done = 0;
    for (channel, (f, len)) in tracks.iter_mut().enumerate() {
        let mut pos = 0;
        while pos < *len {
            let n = (*len - pos).min(WINDOW);
            f.seek(SeekFrom::Start((44 + 2 * pos) as u64))?;
            let mut bytes = vec![0; 2 * n];
            f.read_exact(&mut bytes)?;
            let audio = samples(&bytes);
            let count = cut(&audio, pos + n < *len);
            let part = cache.join(format!("{channel}-{pos}-{count}.txt"));
            let text = if part.exists() {
                fs::read_to_string(&part)?
            } else {
                if engine.is_none() {
                    engine = Some(transcribe_cpp::Model::load(model)?.session()?);
                }
                let text = decode(engine.as_mut().unwrap(), &audio[..count], pos)?;
                atomic(&part, &text)?;
                text
            };
            for line in text.lines().filter(|l| !l.is_empty()) {
                let fields: Vec<&str> = line.split('\t').collect();
                if fields.len() % 2 != 0 {
                    return Err(local("Damaged transcript fragment.", "Повреждён фрагмент").into());
                }
                let mut row = vec![];
                for word in fields.chunks_exact(2) {
                    row.push((word[0].parse()?, word[1].to_owned()));
                }
                heard[channel].push(row);
            }
            pos += count;
            done += count;
            atomic(&dir.join(".progress"), &format!("{}", done * 100 / total))?;
        }
    }
    let labels = labels();
    let [mic, system] = heard;
    // Off by default. An old echo.md is still removed below, since nothing is filtered.
    let (mic, echo) = if echo_enabled(env::var("RECAP_ECHO").ok().as_deref()) {
        echo::split(mic, &system)
    } else {
        (mic, vec![])
    };
    let mut notes = vec![];
    if !echo.is_empty() {
        notes.push(local("The microphone also picked up sound from the Mac. These repeats were removed and saved in echo.md.","Микрофон записал и звук Mac. Эти повторы убраны из текста и сохранены в echo.md."));
        let text: String = echo
            .iter()
            .map(|r| format!("[{}] {}\n\n", stamp((r[0].0 + RATE / 2) / RATE), phrase(r)))
            .collect();
        atomic(&dir.join("echo.md"), &text)?;
    } else if dir.join("echo.md").exists() {
        fs::remove_file(dir.join("echo.md"))?;
    }
    let mut turns = vec![];
    if let Some(model) = env::var_os("RECAP_SPEAKERS") {
        let cache = dir.join(".parts").join("speakers.txt");
        // A missing extra must not cost the user the transcript.
        match speakers::turns(Path::new(&model), &mut tracks[1].0, tracks[1].1, &cache) {
            Ok(found) => turns = found,
            Err(e) => {
                eprintln!("speakers: {e}");
                notes.push(local(
                    "The other voices could not be told apart.",
                    "Не удалось разделить голоса собеседников.",
                ));
            }
        }
    }
    let system = speakers::assign(system, &turns);
    if system.iter().any(|r| r.1.is_some()) {
        notes.push(local("Speaker numbers are experimental. Similar voices may share a number.","Номера собеседников определены экспериментально. Похожие голоса могут получить один номер."));
    }
    let mut rows: Vec<(usize, String, String)> = vec![];
    for row in &mic {
        rows.push((row[0].0, labels[0].to_owned(), phrase(row)));
    }
    for (row, voice) in &system {
        let label = match voice {
            Some(n) => format!(
                "{} {n} · {}",
                local("Speaker", "Собеседник"),
                local("system audio", "система")
            ),
            None => labels[1].to_owned(),
        };
        rows.push((row[0].0, label, phrase(row)));
    }
    rows.sort_by_key(|r| r.0);
    let date = env::var("RECAP_DATE")
        .unwrap_or_else(|_| fs::read_to_string(dir.join("date.txt")).unwrap_or_default());
    let heading = local("Conversation", "Разговор");
    let duration_title = local("Duration", "Длительность");
    let device = local("on device", "локально");
    let mut out = format!(
        "# {heading} · {}\n\n{duration_title} {} · {name} · {device}\n\n",
        date.trim(),
        stamp(duration.div_ceil(RATE))
    );
    out.push_str(local("Labels identify audio sources. System audio may include other apps and notifications. Timestamps are approximate.\n\n","Метки обозначают источник звука. Системная дорожка может включать приложения и уведомления. Таймкоды приблизительные.\n\n"));
    for note in notes {
        out.push_str(&format!("> {note}\n\n"));
    }
    for (i, (_, n)) in tracks.iter().enumerate() {
        if *n == 0 {
            out.push_str(&format!(
                "> {} — {}.\n\n",
                local("No data", "Нет данных"),
                labels[i]
            ))
        }
    }
    if rows.is_empty() {
        out.push_str(local("No speech detected.\n", "Речь не распознана.\n"));
        atomic(&dir.join("no-speech.md"), &out)?;
        return Err(local(
            "No speech detected. Check the audio tracks in Finder.",
            "Речь не распознана. Проверьте дорожки в Finder.",
        )
        .into());
    }
    for (index, (at, label, text)) in rows.iter().enumerate() {
        out.push_str(&format!(
            "<a id=\"t{}\"></a>\n**[{}] {}** — {}\n\n",
            index + 1,
            stamp((at + RATE / 2) / RATE),
            label,
            text
        ));
    }
    atomic(&dir.join("transcript.md"), &out)?;
    latest(dir)?;
    Ok(())
}
fn main() {
    let args: Vec<PathBuf> = env::args_os().skip(1).map(PathBuf::from).collect();
    if args.len() == 1 && args[0] == Path::new("--model") {
        if let Some(path) = discover() {
            println!("{}", path.display());
            return;
        } else {
            std::process::exit(1)
        }
    }
    if args.len() != 2 || args[0].parent().and_then(Path::file_name) != Some("Calls".as_ref()) {
        eprintln!("recap-core …/Calls/ID MODEL");
        std::process::exit(2)
    }
    if let Err(e) = process(&args[0], &args[1]) {
        if e.is::<std::io::Error>()
            || e.is::<transcribe_cpp::Error>()
            || e.is::<std::num::ParseIntError>()
        {
            eprintln!(
                "recap-error: {} {e}",
                local(
                    "Couldn’t process the recording.",
                    "Не удалось обработать запись."
                )
            );
        } else {
            eprintln!("recap-error: {e}");
        }
        std::process::exit(1)
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn long_time() {
        assert_eq!(stamp(3669), "01:01:09")
    }
    #[test]
    fn echo_is_opt_in() {
        assert!(echo_enabled(Some("1")));
        for value in [None, Some(""), Some("0"), Some("true")] {
            assert!(!echo_enabled(value))
        }
    }
    #[test]
    fn split_at_pause() {
        let mut x = vec![0.4; WINDOW];
        x[25 * RATE..26 * RATE].fill(0.);
        assert!((25 * RATE..26 * RATE).contains(&cut(&x, true)));
        assert_eq!(cut(&x, false), WINDOW)
    }
    #[test]
    fn restore_and_publish() {
        let p = env::temp_dir().join(format!("recap-test-{}", std::process::id()));
        let a = p.join("Calls/100");
        let b = p.join("Calls/200");
        for d in [&a, &b] {
            fs::create_dir_all(d).unwrap();
            fs::write(d.join("transcript.md"), d.to_string_lossy().as_bytes()).unwrap()
        }
        let f = a.join("mic.wav");
        fs::write(&f, [0; 145]).unwrap();
        assert_eq!(repair(&f).unwrap().1, 50);
        let data = fs::read(&f).unwrap();
        assert_eq!(&data[40..44], &100u32.to_le_bytes());
        latest(&b).unwrap();
        latest(&a).unwrap();
        assert_eq!(
            fs::read_to_string(p.join("latest.md")).unwrap(),
            b.to_string_lossy()
        );
        fs::remove_file(p.join("latest.md")).unwrap();
        fs::write(p.join("latest.md"), "keep this ordinary file").unwrap();
        latest(&a).unwrap();
        assert_eq!(
            fs::read_to_string(p.join("latest.md")).unwrap(),
            "keep this ordinary file"
        );
        fs::remove_file(p.join("latest.md")).unwrap();
        symlink("some-other-missing-file", p.join("latest.md")).unwrap();
        latest(&a).unwrap();
        assert_eq!(
            fs::read_link(p.join("latest.md")).unwrap(),
            Path::new("some-other-missing-file")
        );
        fs::remove_dir_all(p).unwrap()
    }
}
