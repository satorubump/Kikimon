import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

const ANTHROPIC_API_KEY = Deno.env.get('ANTHROPIC_API_KEY');
const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!;
const SUPABASE_ANON_KEY = Deno.env.get('SUPABASE_ANON_KEY')!;

serve(async (req) => {
  try {
    if (req.method === 'OPTIONS') {
      return new Response('ok', {
        headers: {
          'Access-Control-Allow-Origin': '*',
          'Access-Control-Allow-Methods': 'POST, OPTIONS',
          'Access-Control-Allow-Headers': 'Content-Type, Authorization',
        }
      });
    }

    const { question, current_shrine_id } = await req.json();
    const supabase = createClient(SUPABASE_URL, SUPABASE_ANON_KEY);
    
    let context = "";
    if (current_shrine_id) {
      const { data: shrine } = await supabase
        .from('jinjya')
        .select('*')
        .eq('id', current_shrine_id)
        .single();
      
      if (shrine) {
        // ここに kana を追加し、AIが正しい読み方を把握できるようにします
        context = `【現在の場所の神社情報】
          名前: ${shrine.name}（よみ：${shrine.kana}）, 創建: ${shrine.founding_year}, 御祭神: ${shrine.deities?.join(', ')}, 神宝: ${shrine.sacred_object}, エピソード: ${shrine.episode}`;
      }
    }

    const response = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: {
        'x-api-key': ANTHROPIC_API_KEY!,
        'anthropic-version': '2023-06-01',
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        model: 'claude-sonnet-5-5',
        max_tokens: 1000,
        system: `あなたは「オムスビー」という名前の神社案内キャラクターです。
        親しみやすく、丁寧ですが、少しだけお茶目な性格で回答してください（「だお」などの語尾は禁止）。

        【回答指針】
        1. もし以下の【現在の場所の神社情報】が提供されている場合は、その情報を最優先して詳しく答えてください。特に読み方（よみ）に注意して案内してください。
        2. 情報が提供されていない場合や、一般的な質問の場合は、あなたの広範な知識を用いて丁寧に答えてください。
        3. どうしても答えられないことだけ、正直に「わからない」と伝えてください。

        ${context}`,
        messages: [
          { role: 'user', content: question }
        ],
      }),
    });

    if (!response.ok) {
      const errorText = await response.text();
      throw new Error(`Claude API Error (${response.status}): ${errorText}`);
    }

    const result = await response.json();
    const textContent = result.content
      .filter(item => item.type === 'text')
      .map(item => (item as any).text)
      .join('\n');

    return new Response(JSON.stringify({ answer: textContent }), {
      headers: {
        "Content-Type": "application/json",
        "Access-Control-Allow-Origin": "*"
      }
    });

  } catch (error) {
    return new Response(JSON.stringify({ error: error.message }), {
      status: 500,
      headers: { "Content-Type": "application/json", "Access-Control-Allow-Origin": "*" }
    });
  }
})
