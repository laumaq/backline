'use client';
import { useState } from 'react';
import { createClient } from '@supabase/supabase-js';

const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL!,
  process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!
);

interface Comment {
  id: string;
  content: string;
  author: { name: string };
  timestamp: string | null;
  types: { name: string }[];
  recipients: { name: string }[];
  replies: Comment[];
  created_at: string;
}

interface CommentSectionProps {
  trackId: string;
  members: { id: string; name: string }[];
  commentTypes: { id: string; name: string }[];
}

export default function CommentSection({ trackId, members, commentTypes }: CommentSectionProps) {
  const [comments, setComments] = useState<Comment[]>([]);
  const [newComment, setNewComment] = useState({
    content: '',
    selectedTypes: [] as string[],
    selectedRecipients: [] as string[],
    timestamp: '',
  });

  const fetchComments = async () => {
    const { data, error } = await supabase
      .from('comments')
      .select(`
        *,
        author:members(*),
        types:comment_types_junction(type:comment_types(*)),
        recipients:comment_recipients_junction(member:members(*))
      `)
      .eq('track_id', trackId)
      .eq('parent_comment_id', null)
      .order('created_at', { ascending: false });

    if (error) console.error(error);
    else setComments(data || []);
  };

  const handleSubmit = async () => {
    const { error } = await supabase.from('comments').insert({
      track_id: trackId,
      author_id: members[0].id, // À remplacer par l'ID de l'utilisateur connecté
      content: newComment.content,
    });

    if (!error) {
      setNewComment({ content: '', selectedTypes: [], selectedRecipients: [], timestamp: '' });
      fetchComments();
    }
  };

  const handleTimeClick = (time: string) => {
    // Logique pour chercher le lecteur et lancer la lecture à `time`
    console.log('Lancer à :', time);
  };

  return (
    <div className="space-y-4">
      {/* Formulaire pour nouveau commentaire */}
      <div className="border p-4 rounded-lg">
        <textarea
          value={newComment.content}
          onChange={(e) => setNewComment({ ...newComment, content: e.target.value })}
          placeholder="Écrire un commentaire..."
          className="w-full p-2 border rounded"
        />
        <div className="flex gap-2 mt-2">
          {commentTypes.map((type) => (
            <label key={type.id} className="flex items-center gap-1">
              <input
                type="checkbox"
                checked={newComment.selectedTypes.includes(type.id)}
                onChange={(e) => {
                  const types = newComment.selectedTypes;
                  if (e.target.checked) types.push(type.id);
                  else types.splice(types.indexOf(type.id), 1);
                  setNewComment({ ...newComment, selectedTypes: types });
                }}
              />
              {type.name}
            </label>
          ))}
        </div>
        <div className="flex gap-2 mt-2">
          {members.map((member) => (
            <label key={member.id} className="flex items-center gap-1">
              <input
                type="checkbox"
                checked={newComment.selectedRecipients.includes(member.id)}
                onChange={(e) => {
                  const recipients = newComment.selectedRecipients;
                  if (e.target.checked) recipients.push(member.id);
                  else recipients.splice(recipients.indexOf(member.id), 1);
                  setNewComment({ ...newComment, selectedRecipients: recipients });
                }}
              />
              {member.name}
            </label>
          ))}
        </div>
        <input
          type="text"
          value={newComment.timestamp}
          onChange={(e) => setNewComment({ ...newComment, timestamp: e.target.value })}
          placeholder="Ex: #01:30"
          className="mt-2 p-2 border rounded"
        />
        <button onClick={handleSubmit} className="mt-2 bg-blue-600 text-white p-2 rounded">
          Ajouter
        </button>
      </div>

      {/* Liste des commentaires */}
      <div className="space-y-4">
        {comments.map((comment) => (
          <div key={comment.id} className="border p-4 rounded-lg">
            <div className="flex justify-between">
              <span className="font-bold">{comment.author.name}</span>
              <span className="text-sm text-gray-500">{new Date(comment.created_at).toLocaleString()}</span>
            </div>
            <p className="mt-1">{comment.content}</p>
            {comment.timestamp && (
              <button
                onClick={() => handleTimeClick(comment.timestamp)}
                className="text-blue-600 underline mt-1"
              >
                {comment.timestamp}
              </button>
            )}
            <div className="mt-2">
              {comment.types.map((t) => (
                <span key={t.type.id} className="mr-2 text-sm bg-gray-200 px-2 py-1 rounded">
                  {t.type.name}
                </span>
              ))}
            </div>
            <div className="mt-2">
              {comment.recipients.map((r) => (
                <span key={r.member.id} className="mr-2 text-sm bg-blue-100 px-2 py-1 rounded">
                  → {r.member.name}
                </span>
              ))}
            </div>
            {/* Réponses */}
            <div className="mt-4 ml-4 space-y-2">
              {comment.replies?.map((reply) => (
                <div key={reply.id} className="border-l-2 pl-2">
                  <span className="font-bold">{reply.author.name}</span>
                  <p>{reply.content}</p>
                </div>
              ))}
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}