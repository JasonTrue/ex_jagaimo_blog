// Phoenix LiveView external uploader: PUTs the file directly to the
// presigned S3 url ImageUploadLive.presign_entry/3 vends as entry.meta.url --
// the server never sees the file bytes.
export default function S3Uploader(entries, onViewError) {
  entries.forEach(entry => {
    let { url } = entry.meta
    let xhr = new XMLHttpRequest()
    onViewError(() => xhr.abort())

    xhr.onload = () => {
      if (xhr.status >= 200 && xhr.status < 300) {
        entry.progress(100)
      } else {
        entry.error()
      }
    }
    xhr.onerror = () => entry.error()

    xhr.upload.addEventListener("progress", event => {
      if (event.lengthComputable) {
        let percent = Math.round((event.loaded / event.total) * 100)
        if (percent < 100) {
          entry.progress(percent)
        }
      }
    })

    xhr.open("PUT", url, true)
    xhr.send(entry.file)
  })
}
