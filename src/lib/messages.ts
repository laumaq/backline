// Types des dictionnaires de traduction. Le français (locales/fr.ts) est
// la source : `Messages` en dérive, les autres locales doivent la respecter.

export type Messages = {
  nav: {
    tracks: string;
    setlists: string;
    tasks: string;
    planning: string;
    chat: string;
    record: string;
    upload: string;
    notifications: string;
    partitions: string;
    metro: string;
    tuner: string;
    finances: string;
    forum: string;
    login: string;
    signup: string;
    pricing: string;
    dashboard: string;
    myGroups: string;
    menu: string;
  };
  landing: {
    heroTitle: string;
    heroSub: string;
    ctaSignup: string;
    ctaLogin: string;
    ctaOpen: string;
    featuresTitle: string;
    footer: string;
  };
  auth: {
    loginTitle: string;
    signupTitle: string;
    email: string;
    password: string;
    groupName: string;
    memberName: string;
    submitLogin: string;
    submitSignup: string;
    toSignup: string;
    toLogin: string;
    loading: string;
  };
  groups: {
    title: string;
    subtitle: string;
    empty: string;
    emptyCta: string;
    newGroup: string;
    createTitle: string;
    createSub: string;
    namePh: string;
    memberPh: string;
    submit: string;
    cancel: string;
    notLinkedTitle: string;
    notLinkedBody: string;
    yourUid: string;
    adminHint: string;
  };
  dash: {
    title: string;
    subtitle: string;
    recentTracks: string;
    noTracks: string;
    openTracks: string;
  };
  score: {
    title: string; newScore: string; open: string; save: string; saved: string;
    play: string; stop: string; tempo: string; titlePh: string; addLane: string;
    deleteLane: string; empty: string; duration: string; section: string; beats: string;
    instrPiano: string; instrGuitarClean: string; instrGuitarDrive: string;
    instrGuitarDisto: string; instrBass: string; instrDrums: string;
    accNone: string; clef: string; clefTreble: string; clefBass: string;
    keySig: string; keyNone: string; timeSig: string; deleteNote: string; rest: string; dot: string; erase: string; zoomIn: string; zoomOut: string; lane: string; perRow: string; perRowAuto: string; loopA: string; loopB: string; loopClear: string; print: string; lyric: string; lyricPh: string; tie: string; slur: string; tuplet: string; dyn: string; dynNone: string;
  };
  metro: {
    title: string;
    bpm: string;
    beatsPerBar: string;
    start: string;
    stop: string;
    tap: string;
  };
  tuner: {
    title: string;
    start: string;
    stop: string;
    listening: string;
    waiting: string;
    cents: string;
  };
  mix: {
    title: string;
    projects: string;
    newProject: string;
    addTrack: string;
    addClip: string;
    deleteTrack: string;
    deleteProject: string;
    volume: string;
    pan: string;
    eq: string;
    low: string;
    mid: string;
    high: string;
    highpass: string;
    preview: string;
    rendering: string;
    download: string;
    publish: string;
    publishing: string;
    published: string;
    empty: string;
    trackLabel: string;
    startSec: string;
    offsetSec: string;
    fadeIn: string;
    fadeOut: string;
    save: string;
    clipFrom: string;
    back: string;
    errorDecode: string;
  };
  partitions: {
    title: string;
    file: string;
    titlePh: string;
    noTrack: string;
    allTracks: string;
    tagsPh: string;
    empty: string;
    open: string;
    createdOn: string;
    deleteConfirm: string;
    noFile: string;
    trackFilter: string;
  };
  common: {
    loading: string;
    add: string;
    cancel: string;
    delete: string;
    exportIcs: string;
    markRead: string;
    markAllRead: string;
  };
  kinds: {
    rehearsal: string;
    concert: string;
    jam: string;
    other: string;
  };
  notif: {
    title: string;
    prefs: string;
    saving: string;
    modeLabel: string;
    typesLabel: string;
    inbox: string;
    unread: string;
    empty: string;
    modes: { immediate: string; hourly: string; daily: string };
    types: { comment: string; task: string; event: string; poll: string; chat: string };
    typeIcons: { comment: string; task: string; event: string; poll: string; chat: string };
  };
  home: {
    title: string;
    search: string;
    filterStatus: string;
    filterTag: string;
    allStatuses: string;
    allTags: string;
    error: string; // "Erreur : {msg}"
    empty: string;
    uploadFirst: string;
    versions: string; // "{count} version(s)"
    latest: string;
    recordedOn: string; // "Enregistré le"
    comments: string; // "Commentaires →"
    prevVersions: string; // "Voir les {count} version(s) précédente(s)"
    capo: string; // "capo {n}"
    statuses: {
      draft: string;
      in_progress: string;
      validated: string;
      set_ready: string;
    };
  };
  tasks: {
    title: string;
    all: string;
    todo: string;
    inProgress: string;
    done: string;
    filterAssignee: string;
    allMembers: string;
    newTask: string;
    desc: string;
    unassigned: string;
    noTrack: string;
    due: string;
    nextStatus: string; // "Passer à : {status}"
    createdOn: string; // "créé le"
    noTasks: string;
    newTaskPrefix: string; // "Nouvelle tâche :"
  };
  chat: {
    title: string;
    general: string;
    empty: string;
    placeholder: string;
    send: string;
  };
  setlists: {
    title: string;
    namePh: string;
    create: string;
    empty: string;
    createdOn: string; // "Créée le"
  };
  planning: {
    title: string;
    addRehearsal: string;
    addConcert: string;
    addEvent: string;
    titleOpt: string;
    name: string;
    place: string;
    notes: string;
    noSetlist: string;
    recurrence: string;
    recNone: string;
    recDaily: string;
    recWeekly: string;
    recMonthly: string;
    endMode: string;
    endCount: string;
    endUntil: string;
    endForever: string;
    occurrences: string;
    eventType: string;
    attendance: string;
    allPresent: string;
    attendanceSummary: string; // "{yes} oui · {maybe} peut-être · {no} absents"
    present: string;
    maybe: string;
    absent: string;
    deleteSeriesConfirm: string;
    showPast: string;
    hidePast: string;
    pastItem: string; // "{count} date(s) passée(s)"
    addPoll: string;
    pollQuestion: string;
    deletePollConfirm: string;
    setlistLink: string;
    recurrent: string;
  };
};
