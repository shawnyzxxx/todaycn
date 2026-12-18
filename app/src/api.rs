use crate::store::{Message, Sender, Settings};
use std::sync::mpsc::Sender as MpscSender;

/// 流式响应的一帧：文本增量 / 结束 / 错误。
#[derive(Clone, Debug)]
pub enum StreamChunk {
    Text(String),
    Done,
    Error(String),
}

/// Build the request body for an OpenAI-compatible chat completion (non-streaming, kept as reference).
#[allow(dead_code)]
pub fn request_body(settings: &Settings, history: &[Message], profile_about: &str) -> String {
    let system = format!(
        "你是 {}，一个住在用户电脑里的私人助理。称呼用户为「{}」。用简体中文、简短、具体、像朋友一样说话。用户的资料：{}",
        settings.agent_name, settings.profile_name, profile_about
    );
    let mut msgs: Vec<serde_json::Value> = vec![serde_json::json!({
        "role": "system",
        "content": system,
    })];
    for m in history {
        let role = match m.from {
            Sender::User => "user",
            Sender::Agent => "assistant",
        };
        msgs.push(serde_json::json!({ "role": role, "content": m.text }));
    }
    serde_json::json!({
        "model": settings.model,
        "messages": msgs,
        "stream": false,
    })
    .to_string()
}

/// Ask (non-streaming, kept as reference).
#[allow(dead_code)]
pub fn ask(
    settings: &Settings,
    history: &[Message],
    profile_about: &str,
) -> Result<String, String> {
    if settings.api_key.trim().is_empty() {
        return Err("还没有填 API Key（打开设置在第三方 API 里填一个）".into());
    }
    let url = format!(
        "{}/chat/completions",
        settings.base_url.trim_end_matches('/')
    );
    let body = request_body(settings, history, profile_about);
    let text = post_with_retry(&url, &settings.api_key, &body)?;
    let json: serde_json::Value =
        serde_json::from_str(&text).map_err(|_| "模型返回的不是 JSON".to_string())?;
    let reply = json["choices"][0]["message"]["content"]
        .as_str()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .ok_or_else(|| "模型没有给出内容".to_string())?;
    Ok(reply.to_string())
}

/// POST with retry (non-streaming, kept as reference).
#[allow(dead_code)]
fn post_with_retry(url: &str, key: &str, body: &str) -> Result<String, String> {
    const ATTEMPTS: u32 = 3;
    let mut last = String::new();
    for attempt in 0..ATTEMPTS {
        if attempt > 0 {
            let backoff = 700u64 * attempt as u64;
            std::thread::sleep(std::time::Duration::from_millis(backoff));
        }
        let agent = ureq::AgentBuilder::new()
            .timeout(std::time::Duration::from_secs(120))
            .build();
        match agent
            .post(url)
            .set("Authorization", &format!("Bearer {key}"))
            .set("Content-Type", "application/json")
            .send_string(body)
        {
            Ok(resp) => match resp.into_string() {
                Ok(text) => return Ok(text),
                Err(e) => last = format!("读响应失败：{e}"),
            },
            Err(ureq::Error::Status(code, resp)) => {
                let text = resp.into_string().unwrap_or_default();
                last = format!("模型返回 {code}：{}", first_chars(&text, 200));
                if !(500..600).contains(&code) {
                    return Err(last);
                }
            }
            Err(e) => {
                let msg = e.to_string();
                let retryable = msg.contains("10054")
                    || msg.contains("timed out")
                    || msg.contains("connection")
                    || msg.contains("IO error");
                last = format!("连不上模型服务：{msg}");
                if !retryable {
                    return Err(last);
                }
            }
        }
    }
    Err(last)
}

fn first_chars(s: &str, n: usize) -> String {
    s.chars().take(n).collect()
}

/// 流式请求：把 SSE 的每个 content delta 通过 tx 发送给 UI 线程。
/// 调用方应在独立线程中运行此函数。
pub fn ask_stream(
    settings: &Settings,
    history: &[Message],
    profile_about: &str,
    tx: MpscSender<StreamChunk>,
) {
    let api_key = settings.api_key.trim();
    if api_key.is_empty() {
        let _ = tx.send(StreamChunk::Error("还没有填 API Key".into()));
        return;
    }
    let url = format!(
        "{}/chat/completions",
        settings.base_url.trim_end_matches('/')
    );
    let body = serde_json::json!({
        "model": settings.model,
        "messages": request_messages(settings, history, profile_about),
        "stream": true,
    })
    .to_string();

    let agent = ureq::AgentBuilder::new()
        .timeout(std::time::Duration::from_secs(300))
        .build();
    let resp = match agent
        .post(&url)
        .set("Authorization", &format!("Bearer {api_key}"))
        .set("Content-Type", "application/json")
        .send_string(&body)
    {
        Ok(r) => r,
        Err(e) => {
            let _ = tx.send(StreamChunk::Error(format!("连不上模型服务：{e}")));
            return;
        }
    };

    let status = resp.status();
    if status != 200 {
        let text = resp.into_string().unwrap_or_default();
        let _ = tx.send(StreamChunk::Error(format!(
            "模型返回 {}：{}",
            status,
            first_chars(&text, 200)
        )));
        return;
    }

    let reader = resp.into_reader();
    use std::io::{BufRead, BufReader};
    let buf = BufReader::new(reader);
    for line in buf.lines() {
        let line = match line {
            Ok(l) => l,
            Err(_) => {
                let _ = tx.send(StreamChunk::Error("读取流式响应失败".into()));
                return;
            }
        };
        let line = line.trim().to_string();
        if line.is_empty() {
            continue;
        }
        if line.starts_with("data: ") {
            let data = line[6..].trim();
            if data == "[DONE]" {
                let _ = tx.send(StreamChunk::Done);
                return;
            }
            // 解析 JSON delta
            if let Ok(json) = serde_json::from_str::<serde_json::Value>(data) {
                if let Some(content) = json["choices"][0]["delta"]["content"].as_str() {
                    if !content.is_empty() {
                        if tx.send(StreamChunk::Text(content.to_string())).is_err() {
                            return; // 接收端已断开
                        }
                    }
                }
            }
        }
    }
    let _ = tx.send(StreamChunk::Done);
}

fn request_messages(settings: &Settings, history: &[Message], profile_about: &str) -> Vec<serde_json::Value> {
    let system = format!(
        "你是 {}，一个住在用户电脑里的私人助理。称呼用户为「{}」。用简体中文、简短、具体、像朋友一样说话。用户的资料：{}",
        settings.agent_name, settings.profile_name, profile_about
    );
    let mut msgs: Vec<serde_json::Value> = vec![serde_json::json!({
        "role": "system",
        "content": system,
    })];
    for m in history {
        let role = match m.from {
            Sender::User => "user",
            Sender::Agent => "assistant",
        };
        msgs.push(serde_json::json!({ "role": role, "content": m.text }));
    }
    msgs
}
