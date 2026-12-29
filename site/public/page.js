// Everything drawn on the canvas comes from paint.wasm, which is Blood code:
// site/blood/src/paint.blood and the app's own src/modules/mel.blood.
const RATE = 16000
const $ = id => document.getElementById(id)
const canvas = $("picture"), head = $("head"), words = $("words"), note = $("note"), clip = $("clip"), play = $("play"), mic = $("mic")

// Bloodtalk's own output for clip.wav: start in ms, word.
const HEARD = [[480, "It"], [640, "is"], [880, "obviously"], [1520, "unnecessary"], [2480, "for"], [2640, "us"], [2800, "to"], [3040, "point"], [3280, "out"], [3520, "how"], [3760, "luminous"], [4560, "these"], [4800, "criticisms"], [5680, "are,"], [6400, "how"], [6800, "delicate"], [7520, "in"], [7840, "expression."]]

for (const button of document.querySelectorAll("[data-copy]")) {
  button.onclick = async () => {
    try { await navigator.clipboard.writeText(button.previousElementSibling.textContent); button.textContent = "Copied" }
    catch { getSelection().selectAllChildren(button.previousElementSibling); button.textContent = "Press Ctrl+C" }
    setTimeout(() => button.textContent = "Copy", 1600)
  }
}

const { instance: { exports: blood } } = await WebAssembly.instantiate(await (await fetch("paint.wasm")).arrayBuffer(), {})
blood.__wasm_call_ctors?.()
const height = blood.height()
let listening = null
let room = 0, soundAt = 0, pixelsAt = 0

function paint(sound) {
  const width = blood.columns(sound.length), size = width * height * 4
  if (sound.length > room) {
    room = sound.length
    soundAt = blood.blood_alloc(room * 4, 16) >>> 0
    pixelsAt = blood.blood_alloc(size, 16) >>> 0
  }
  new Float32Array(blood.memory.buffer, soundAt, sound.length).set(sound)
  const start = performance.now()
  blood.paint(soundAt, sound.length, pixelsAt, size)
  const took = performance.now() - start
  if (canvas.width !== width) canvas.width = width
  canvas.getContext("2d").putImageData(new ImageData(new Uint8ClampedArray(blood.memory.buffer, pixelsAt, size), width, height), 0, 0)
  return took
}

const file = await (await fetch(clip.getAttribute("src"))).arrayBuffer()
const recorded = Float32Array.from(new Int16Array(file, 44), x => x / 32768)
const seconds = recorded.length / RATE

function showClip() {
  const took = paint(recorded)
  $("cost").textContent = `Your browser just drew ${seconds.toFixed(0)} seconds of sound with it in ${took.toFixed(0)} ms.`
  words.replaceChildren(...HEARD.flatMap(([, word]) => {
    const span = document.createElement("span")
    span.textContent = word
    return [span, " "]
  }))
  spread()
}

// Words sit at the moment they were said, pushed right where they would touch.
function spread() {
  const width = words.clientWidth
  let free = 0
  ;[...words.children].forEach((span, i) => {
    const left = Math.max(HEARD[i][0] / 1000 / seconds * width, free)
    span.style.left = left / width * 100 + "%"
    free = left + span.offsetWidth + width * .004
  })
}
addEventListener("resize", () => { if (!listening) spread() })
document.fonts.ready.then(() => { if (!listening) spread() })
showClip()

function follow() {
  const now = clip.currentTime
  head.hidden = clip.paused
  head.style.left = now / seconds * 100 + "%"
  ;[...words.children].forEach((span, i) => span.classList.toggle("later", !clip.paused && HEARD[i][0] > now * 1000))
  if (!clip.paused) requestAnimationFrame(follow)
}
clip.onplay = () => { play.textContent = "Stop"; follow() }
clip.onpause = () => { play.textContent = "Play the clip"; follow() }
play.onclick = () => {
  if (!clip.paused) return clip.pause()
  if (listening) stopListening()
  clip.currentTime = 0
  clip.play()
}

// The microphone: the last 8 seconds, painted again and again. Nothing is sent.
const TAP = `registerProcessor("tap", class extends AudioWorkletProcessor {
  process([input]) { if (input[0]) this.port.postMessage(input[0].slice()); return true }
})`
const clipNote = note.textContent

function stopListening() {
  listening.stream.getTracks().forEach(track => track.stop())
  listening.context.close()
  listening = null
  mic.textContent = "Use my microphone"
  note.textContent = clipNote
  showClip()
}

mic.onclick = async () => {
  if (listening) return stopListening()
  clip.pause()
  mic.disabled = true
  try {
    const stream = await navigator.mediaDevices.getUserMedia({ audio: true })
    const context = new AudioContext()
    await context.audioWorklet.addModule(URL.createObjectURL(new Blob([TAP], { type: "text/javascript" })))
    const tap = new AudioWorkletNode(context, "tap")
    context.createMediaStreamSource(stream).connect(tap)
    const recent = new Float32Array(8 * RATE), step = context.sampleRate / RATE
    let sum = 0, count = 0, due = step, fresh = []
    tap.port.onmessage = ({ data }) => {
      for (const x of data) { sum += x; count++; if (--due <= 0) { fresh.push(sum / count); sum = count = 0; due += step } }
    }
    const me = listening = { stream, context }
    mic.textContent = "Stop listening"
    words.textContent = ""
    note.textContent = "Your voice, drawn as you speak. It stays in this tab. The app also turns it into text."
    const draw = () => {
      if (listening !== me) return
      if (fresh.length) {
        const part = fresh.slice(-recent.length)
        recent.copyWithin(0, part.length); recent.set(part, recent.length - part.length); fresh = []
        paint(recent)
      }
      requestAnimationFrame(draw)
    }
    draw()
  } catch (error) {
    note.textContent = error.name === "NotAllowedError" ? "The browser did not allow the microphone." : "No microphone could be opened."
  }
  mic.disabled = false
}
