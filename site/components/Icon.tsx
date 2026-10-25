/** Line icons for feature cards (names match the admin panel's "icon" column). */
const P: Record<string, string> = {
  chat: 'M4 5h16v11H9l-5 4zM8 9h8M8 12h5',
  split: 'M12 3v18M5 8l7-5 7 5M7 21h10',
  pay: 'M3 7h18v12H3zM3 11h18M7 15h4',
  money: 'M3 7h16a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2zM3 7l12-4 2 4M16 13h2',
  feed: 'M4 4h16v6H4zM4 14h7v6H4zM15 14h5M15 18h5',
  call: 'M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2',
  plan: 'M4 6h16v14H4zM4 10h16M9 3v6M15 3v6M8 15l2 2 5-5',
  calendar: 'M4 6h16v14H4zM4 10h16M9 3v6M15 3v6M8 14h2M14 14h2M8 17h2',
  shield: 'M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6zM9 12l2 2 4-4',
  avatar: 'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM4 21a8 8 0 0 1 16 0',
  bell: 'M6 16V11a6 6 0 0 1 12 0v5l2 2H4zM10 21h4',
  heart: 'M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z',
};

export default function Icon({ name, color = '#8beac4' }: { name: string; color?: string }) {
  return (
    <svg viewBox="0 0 24 24" fill="none" stroke={color} strokeWidth={1.8} strokeLinecap="round" strokeLinejoin="round" aria-hidden>
      <path d={P[name] ?? P.heart} />
    </svg>
  );
}

export const tones: Record<string, string> = {
  chat: '#5c7cfa', split: '#ff8a3d', pay: '#14c79a', money: '#91a7ff', feed: '#e6399b', call: '#22d3ee',
  plan: '#a78bfa', calendar: '#f5c542', shield: '#8beac4', avatar: '#fb7185', bell: '#ff8a3d', heart: '#e6399b',
};
