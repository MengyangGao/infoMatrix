use fetcher::{read_body_limited, read_text_limited};
use std::{
    io::{Read, Write},
    net::TcpListener,
};

fn server(response: Vec<u8>) -> (String, std::thread::JoinHandle<()>) {
    let socket = TcpListener::bind("127.0.0.1:0").unwrap();
    let url = format!("http://{}/", socket.local_addr().unwrap());
    let worker = std::thread::spawn(move || {
        let (mut stream, _) = socket.accept().unwrap();
        let mut request = [0; 4096];
        let _ = stream.read(&mut request);
        let _ = stream.write_all(&response);
    });
    (url, worker)
}
#[tokio::test]
async fn enforces_limit_without_content_length() {
    let (url,worker)=server(b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n10\r\n0123456789abcdef\r\n0\r\n\r\n".to_vec());
    let response =
        reqwest::Client::builder().no_proxy().build().unwrap().get(url).send().await.unwrap();
    assert!(read_body_limited(response, 8).await.unwrap_err().to_string().contains("limit"));
    worker.join().unwrap();
}
#[tokio::test]
async fn decodes_declared_html_charset_within_limit() {
    let mut response=b"HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=windows-1252\r\nContent-Length: 4\r\nConnection: close\r\n\r\ncaf".to_vec();
    response.push(0xe9);
    let (url, worker) = server(response);
    let response =
        reqwest::Client::builder().no_proxy().build().unwrap().get(url).send().await.unwrap();
    assert_eq!(read_text_limited(response, 8).await.unwrap(), "café");
    worker.join().unwrap();
}
