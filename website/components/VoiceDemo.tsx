"use client";

import {
  type KeyboardEvent,
  type PointerEvent,
  useCallback,
  useEffect,
  useRef,
  useState,
} from "react";

import { latestDmgUrl } from "@/app/site";

type AppContextId = "slack" | "cursor" | "mail" | "messages" | "hinglish";

type DemoScenario = {
  id: AppContextId;
  app: string;
  surface: string;
  persona: string;
  langBadge: string;
  spoken: string;
  polished: string;
  appliedFixes: readonly string[];
  latencyLabel: string;
};

const scenarios: readonly DemoScenario[] = [
  {
    id: "slack",
    app: "Slack",
    surface: "#release-ops",
    persona: "Clean",
    langBadge: "EN",
    spoken:
      "so um hey Priya can we move the beta release to Friday no wait make that Thursday at 3 pm and tag @infra",
    polished:
      "Hey Priya, can we move the beta release to Thursday at 3:00 PM and tag @infra?",
    appliedFixes: ["Filler removal", "Backtracked: Friday → Thursday", "Clean persona"],
    latencyLabel: "38 ms local 2nd pass",
  },
  {
    id: "cursor",
    app: "Cursor",
    surface: "TinyASRBridge.swift",
    persona: "Developer",
    langBadge: "EN · Dict",
    spoken:
      "uh add a retry wrapper around tiny asr transcribe chunk using exponential backoff in swift concurrency",
    polished:
      "Add a retry wrapper around `TinyASR.transcribeChunk()` using exponential backoff in Swift Concurrency.",
    appliedFixes: ["Dictionary: TinyASR", "Developer syntax", "Backticks & casing"],
    latencyLabel: "41 ms local 2nd pass",
  },
  {
    id: "mail",
    app: "Mail",
    surface: "Re: Q3 Launch Deck",
    persona: "Formal",
    langBadge: "EN · Snippet",
    spoken:
      "hi Elena thanks for sending over the deck um let us lock in next week here is my calendar link",
    polished:
      "Hi Elena,\n\nThank you for sending over the deck. Let's lock in a time next week—here is my calendar link: cal.com/alex-chen/30min\n\nBest regards,",
    appliedFixes: ["Formal persona", "Snippet: my calendar link", "TinyPar paragraphs"],
    latencyLabel: "44 ms local 2nd pass",
  },
  {
    id: "messages",
    app: "Messages",
    surface: "Rohan",
    persona: "Casual",
    langBadge: "EN",
    spoken:
      "yo are we still on for filter coffee at 4 actually wait let us do 4 30 near Indiranagar",
    polished: "yo still on for filter coffee at 4:30 near Indiranagar?",
    appliedFixes: ["Casual persona", "Backtracked: 4 → 4:30", "Dictionary: Indiranagar"],
    latencyLabel: "32 ms local 2nd pass",
  },
  {
    id: "hinglish",
    app: "Hinglish / Hindi",
    surface: "Team WhatsApp",
    persona: "Bilingual",
    langBadge: "HI · EN",
    spoken:
      "haan yaar kal subah ten thirty ko standup rakhte hain um aur build ship kar denge",
    polished:
      "Haan yaar, kal subah 10:30 ko standup rakhte hain aur build ship kar denge.",
    appliedFixes: ["TinyLID auto-detect", "Hinglish code-switching", "100% offline"],
    latencyLabel: "36 ms local 2nd pass",
  },
];

type DemoStage = "ready" | "listening" | "polishing" | "inserted";

export function VoiceDemo() {
  const [activeId, setActiveId] = useState<AppContextId>("slack");
  const scenario = scenarios.find((item) => item.id === activeId) ?? scenarios[0];

  const [transcript, setTranscript] = useState(scenario.polished);
  const [stage, setStage] = useState<DemoStage>("ready");
  const [isAutoPlay, setIsAutoPlay] = useState(false);

  const isRecording = useRef(false);
  const pressedAt = useRef<number>(0);
  const activeScenarioRef = useRef<DemoScenario>(scenario);
  const transcriptionTimer = useRef<ReturnType<typeof setInterval> | null>(null);
  const polishingTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const resetTimer = useRef<ReturnType<typeof setTimeout> | null>(null);

  useEffect(() => {
    activeScenarioRef.current = scenario;
  }, [scenario]);

  const clearTimers = useCallback(() => {
    if (transcriptionTimer.current) clearInterval(transcriptionTimer.current);
    if (polishingTimer.current) clearTimeout(polishingTimer.current);
    if (resetTimer.current) clearTimeout(resetTimer.current);
    transcriptionTimer.current = null;
    polishingTimer.current = null;
    resetTimer.current = null;
  }, []);

  const finishRecording = useCallback(() => {
    if (!isRecording.current) return;

    isRecording.current = false;
    setIsAutoPlay(false);
    if (transcriptionTimer.current) clearInterval(transcriptionTimer.current);
    transcriptionTimer.current = null;
    setStage("polishing");

    const target = activeScenarioRef.current;
    polishingTimer.current = setTimeout(() => {
      setTranscript(target.polished);
      setStage("inserted");
      resetTimer.current = setTimeout(() => setStage("ready"), 2200);
    }, 390);
  }, []);

  const cancelRecording = useCallback(() => {
    if (!isRecording.current) return;
    clearTimers();
    isRecording.current = false;
    setIsAutoPlay(false);
    setTranscript(activeScenarioRef.current.polished);
    setStage("ready");
  }, [clearTimers]);

  const startRecording = useCallback(
    (autoFinishWhenComplete = false) => {
      if (isRecording.current) return;

      clearTimers();
      isRecording.current = true;
      pressedAt.current = Date.now();
      setIsAutoPlay(autoFinishWhenComplete);
      setStage("listening");
      setTranscript("");

      const targetSpoken = activeScenarioRef.current.spoken;
      let index = 0;

      transcriptionTimer.current = setInterval(() => {
        index = Math.min(index + 3, targetSpoken.length);
        setTranscript(targetSpoken.slice(0, index));

        if (index >= targetSpoken.length) {
          if (transcriptionTimer.current) {
            clearInterval(transcriptionTimer.current);
            transcriptionTimer.current = null;
          }
          if (autoFinishWhenComplete || Date.now() - pressedAt.current < 260) {
            polishingTimer.current = setTimeout(() => {
              finishRecording();
            }, 220);
          }
        }
      }, 28);
    },
    [clearTimers, finishRecording],
  );

  const handleRelease = useCallback(() => {
    if (!isRecording.current) return;
    const heldMs = Date.now() - pressedAt.current;

    // Quick click/tap (< 260ms) switches cleanly to full auto-play so visitors see the complete demo.
    if (heldMs < 260) {
      setIsAutoPlay(true);
      const targetSpoken = activeScenarioRef.current.spoken;
      if (!transcriptionTimer.current) {
        finishRecording();
      } else {
        // Let the streaming interval finish, then finalize automatically.
        clearTimers();
        let index = Math.min(18, targetSpoken.length);
        setTranscript(targetSpoken.slice(0, index));
        transcriptionTimer.current = setInterval(() => {
          index = Math.min(index + 3, targetSpoken.length);
          setTranscript(targetSpoken.slice(0, index));
          if (index >= targetSpoken.length) {
            if (transcriptionTimer.current) {
              clearInterval(transcriptionTimer.current);
              transcriptionTimer.current = null;
            }
            polishingTimer.current = setTimeout(() => {
              finishRecording();
            }, 220);
          }
        }, 24);
      }
      return;
    }

    finishRecording();
  }, [clearTimers, finishRecording]);

  const handleSelectScenario = (next: DemoScenario) => {
    clearTimers();
    isRecording.current = false;
    setIsAutoPlay(false);
    setActiveId(next.id);
    activeScenarioRef.current = next;
    setTranscript(next.polished);
    setStage("ready");
  };

  useEffect(() => {
    const handleVisibilityChange = () => {
      if (document.hidden) cancelRecording();
    };
    const handleGlobalKeyDown = (event: globalThis.KeyboardEvent) => {
      if (event.key === "Escape" && isRecording.current) {
        cancelRecording();
      }
    };

    document.addEventListener("visibilitychange", handleVisibilityChange);
    window.addEventListener("keydown", handleGlobalKeyDown);
    return () => {
      document.removeEventListener("visibilitychange", handleVisibilityChange);
      window.removeEventListener("keydown", handleGlobalKeyDown);
      clearTimers();
    };
  }, [cancelRecording, clearTimers]);

  const handlePointerDown = (event: PointerEvent<HTMLButtonElement>) => {
    event.preventDefault();
    event.currentTarget.setPointerCapture?.(event.pointerId);
    startRecording(false);
  };

  const handleKeyDown = (event: KeyboardEvent<HTMLButtonElement>) => {
    if ((event.code === "Space" || event.code === "Enter") && !event.repeat) {
      event.preventDefault();
      startRecording(false);
    }
  };

  const handleKeyUp = (event: KeyboardEvent<HTMLButtonElement>) => {
    if (event.code === "Space" || event.code === "Enter") {
      event.preventDefault();
      handleRelease();
    }
  };

  const listening = stage === "listening";
  const polishing = stage === "polishing";
  const inserted = stage === "inserted";

  const pillLabel = listening
    ? isAutoPlay
      ? "Streaming · 155× RT"
      : "Listening · Release to insert"
    : polishing
      ? "2nd pass…"
      : inserted
        ? "Inserted locally"
        : "Hold fn · Offline";

  return (
    <>
      <div className="voice-instrument" aria-label="Interactive Quill 2.0 voice typing demonstration">
        <div className="demo-app-bar" role="tablist" aria-label="Switch app context">
          {scenarios.map((item) => {
            const active = item.id === scenario.id;
            return (
              <button
                key={item.id}
                type="button"
                role="tab"
                id={`demo-tab-${item.id}`}
                aria-selected={active}
                aria-controls="demo-transcript-panel"
                className={`demo-tab${active ? " is-selected" : ""}`}
                onClick={() => handleSelectScenario(item)}
              >
                <span>{item.app}</span>
                <small>{item.persona}</small>
              </button>
            );
          })}
        </div>

        <div
          className={`transcript-stage${listening ? " is-streaming" : ""}${inserted ? " is-inserted" : ""}`}
          id="demo-transcript-panel"
          role="tabpanel"
          aria-labelledby={`demo-tab-${scenario.id}`}
        >
          <div className="stage-header">
            <span className="stage-label">
              {scenario.app} · {scenario.surface}
            </span>
            <span className="stage-persona">
              {listening ? "Live TinyASR stream" : `${scenario.persona} style · ${scenario.latencyLabel}`}
            </span>
          </div>

          <div className="transcript-body">
            <p
              className={`transcript${listening ? " is-raw-stream" : ""}`}
              aria-live="polite"
            >
              {transcript}
            </p>
            <span className="cursor" aria-hidden="true" />
          </div>

          <div className="stage-footer">
            {listening ? (
              <span className="stage-hint">
                First-pass streaming preview on-device · Press <kbd>Esc</kbd> to cancel
              </span>
            ) : (
              <div className="fix-tags" aria-label="On-device enhancements applied">
                {scenario.appliedFixes.map((fix) => (
                  <span className="fix-tag" key={fix}>
                    {fix}
                  </span>
                ))}
              </div>
            )}
          </div>
        </div>

        <button
          type="button"
          className={`recording-pill${listening ? " is-listening" : ""}${polishing ? " is-polishing" : ""}${inserted ? " is-inserted" : ""}`}
          onClick={() => {
            if (isRecording.current) {
              finishRecording();
            } else {
              startRecording(true);
            }
          }}
          aria-label="Play interactive Quill Flow Bar demo"
        >
          <span className="pill-lang">{scenario.langBadge}</span>
          <div className="waveform" aria-hidden="true">
            {Array.from({ length: 9 }, (_, index) => (
              <i key={index} />
            ))}
          </div>
          <span className="pill-label">{pillLabel}</span>
        </button>
      </div>

      <div className="hero-actions" id="download">
        <a
          className="action-card action-primary"
          href={latestDmgUrl}
          aria-label="Download Quill 2.0 DMG for macOS 14 or later"
        >
          <span>
            <small>macOS 14+ · Apple Silicon &amp; Intel · Free</small>
            Download Quill 2.0
          </span>
          <span className="action-icon" aria-hidden="true">
            ↓
          </span>
        </a>
        <button
          id="demo-hold-trigger"
          className={`action-card action-demo${listening ? " is-active" : ""}`}
          type="button"
          aria-pressed={listening}
          onPointerDown={handlePointerDown}
          onPointerUp={handleRelease}
          onPointerCancel={cancelRecording}
          onLostPointerCapture={() => {
            if (isRecording.current && !isAutoPlay) handleRelease();
          }}
          onKeyDown={handleKeyDown}
          onKeyUp={handleKeyUp}
        >
          <span>
            <small>Interactive demo · {scenario.app}</small>
            <span>{listening ? "Release to refine & insert" : "Hold or click to try Quill"}</span>
          </span>
          <span className="shortcut" aria-hidden="true">
            <kbd>fn</kbd>
            <span className="shortcut-or">or</span>
            <kbd>⌥ Space</kbd>
          </span>
        </button>
      </div>
    </>
  );
}
