import { useState } from 'react';
import { Panel } from './panels';
export function Planner({
  initial,
  close,
  review,
}: {
  initial: string;
  close: () => void;
  review: (draft: string) => void;
}) {
  const [task, setTask] = useState(initial.slice(0, 800)),
    [date, setDate] = useState('');
  const when = new Date(date);
  function preset(hours: number) {
    const d = new Date(Date.now() + hours * 3600000);
    if (hours === 24) d.setHours(9, 0, 0, 0);
    setDate(new Date(+d - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16));
  }
  return (
    <Panel title="Plan a reminder" close={close}>
      <p>Edit the text and choose a time. You’ll review the request before sending it to Jhamgat AI.</p>
      <textarea
        className="field"
        rows={3}
        maxLength={800}
        placeholder="What should I remind you about?"
        value={task}
        onChange={(e) => setTask(e.target.value)}
      />
      <div className="prompts">
        <button onClick={() => preset(1)}>In an hour</button>
        <button onClick={() => preset(24)}>Tomorrow at 9 AM</button>
      </div>
      <h3>When · {Intl.DateTimeFormat().resolvedOptions().timeZone}</h3>
      <input className="field" type="datetime-local" value={date} onChange={(e) => setDate(e.target.value)} />
      <button
        className="primary"
        disabled={!task.trim() || !(+when > Date.now())}
        onClick={() =>
          review(
            'Remind me on ' +
              when.toLocaleString('en-US', { dateStyle: 'full', timeStyle: 'short', timeZone: 'Asia/Kathmandu' }) +
              ' (Nepal time) about this note: ' +
              JSON.stringify(task.trim()),
          )
        }
      >
        Review with Jhamgat AI
      </button>
    </Panel>
  );
}
