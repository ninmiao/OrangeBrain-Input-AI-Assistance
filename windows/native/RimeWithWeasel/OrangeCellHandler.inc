#include "OrangeCellKeySettings.h"
#include "OrangeCellAccent.h"
#include "OrangeCellTyping.h"
// Included in RimeWithWeasel.cpp; all entry points already serialized by upstream IPC.
constexpr size_t kOrangeCellLocalCandidates=60;
void RimeWithWeaselHandler::_OrangeCellScheduleAi(
    WeaselSessionId id, const orangecell::KeyPreferences& prefs) {
  auto& z = m_orangecell[id];
  z.placement = orangecell::aiPlacement(prefs.aiPlacement);
  if (!z.allowAutomaticAi(prefs.aiEnabled)) {
    m_orangecell_ai.cancel(id);
    return;
  }
  // Do not reserve space for optional alternative corrections.
  z.reserveAiSlots(prefs.assistantEnabled ? 2 : 1);
  m_orangecell_ai.submit({id, z.revision,
      z.partialSelection && !z.preedit.empty() ? wtou8(z.preedit) : z.input,
      z.chinese, z.traditional, z.before, z.after});
}

void RimeWithWeaselHandler::_OrangeCellRefresh(WeaselSessionId id) {
  auto& z=m_orangecell[id];z.local.clear();z.ai.clear();z.reserved=0;z.rebuild();z.preedit.clear();
  const auto prefs=orangecell::currentKeyPreferences();
  auto session=to_session_id(id);
  if(z.input.empty() || !z.chinese)rime_api->clear_composition(session);
  if(z.chinese&&!z.input.empty()) {
    std::string pinyin=z.input;std::replace(pinyin.begin(),pinyin.end(),' ','\'');
    rime_api->set_option(session,"ascii_mode",false);
    rime_api->set_option(session,"traditionalization",z.traditional);
    if(RIME_API_AVAILABLE(rime_api,set_input))rime_api->set_input(session,pinyin.c_str());
    RIME_STRUCT(RimeContext,ctx);
    if(rime_api->get_context(session,&ctx)) {
      // The whole Rime list, not only its first page (that cut the menu to about
      // two pages). Capped so a very long menu cannot slow a keystroke.
      RimeCandidateListIterator iterator{};
      if(rime_api->candidate_list_begin(session,&iterator)) {
        while(z.local.size()<kOrangeCellLocalCandidates&&rime_api->candidate_list_next(&iterator))
          if(iterator.candidate.text)z.add(u8tow(iterator.candidate.text),L"Rime",iterator.index);
        rime_api->candidate_list_end(&iterator);
      } else for(int i=0;i<ctx.menu.num_candidates;i++)z.add(u8tow(ctx.menu.candidates[i].text),L"Rime",i);
      if(z.partialSelection && ctx.composition.preedit) {
        z.preedit=u8tow(ctx.composition.preedit);
        z.preeditCaret=u8tow(std::string(ctx.composition.preedit).substr(0,ctx.composition.cursor_pos)).size();
      }
      rime_api->free_context(&ctx);
    }
  }
  if (z.chinese && !z.partialSelection && !z.input.empty()) {
    const auto schema = _OrangeCellSchema(id);
    if (!schema.empty()) {
      const auto toWide = [](const std::string& text) { return u8tow(text); };
      const auto plan = orangecell::typing::suggest(WeaselSharedDataPath(), schema, z.input);
      orangecell::mergeTyping(z, plan, toWide);
      // What was remembered is in the script it was chosen in.
      auto& learner = orangecell::typing::Learner::instance();
      const auto remembered = z.traditional ? std::vector<orangecell::typing::Remembered>()
                                            : learner.recall(schema, z.input);
      orangecell::mergeGuesses(z, remembered, learner.respell(schema, z.traditional, z.input), toWide);
    }
  }
  if(!z.input.empty()) {
    z.add(u8tow(z.input),z.chinese?L"原文":L"Original");
  }
  if (prefs) _OrangeCellScheduleAi(id, *prefs);
  else m_orangecell_ai.cancel(id);
}
std::string RimeWithWeaselHandler::_OrangeCellSchema(WeaselSessionId id) {
  char schema[128]{};
  return rime_api->get_current_schema(to_session_id(id), schema, sizeof(schema)) ? schema : "";
}
bool RimeWithWeaselHandler::_OrangeCellChoose(WeaselSessionId id,size_t index) {
  using orangecell::typing::Learner;
  using orangecell::typing::Source;
  auto& z=m_orangecell[id];
  if(index>=z.candidates.size())return false;
  const int nativeIndex=z.rimeIndices[index];
  if(nativeIndex==orangecell::kReservedSlot)return false;
  z.picked|=index>0;
  if(nativeIndex<0) {
    // Rime did not offer these, so it has to be taught. The original text, AI answers and emoticons are no corrections.
    const auto& comment=z.comments[index];
    const bool ai=comment==L"AI 纠错";
    if(z.chinese&&(ai||comment.rfind(L"→ ",0)==0||comment.rfind(L"↺ ",0)==0))
      Learner::instance().chosen(_OrangeCellSchema(id),z.traditional,z.input,wtou8(z.candidates[index]),
                                 ai?Source::Ai:z.picked?Source::Choice:Source::Default,true);
    z.choose(index);return true;
  }
  const auto session=to_session_id(id);
  if(!rime_api->select_candidate(session,size_t(nativeIndex)))return false;
  RIME_STRUCT(RimeCommit,commit);
  if(rime_api->get_commit(session,&commit)) {
    if(commit.text) {
      z.commit=u8tow(commit.text);
      Learner::instance().chosen(_OrangeCellSchema(id),z.traditional,z.input,commit.text,
                                 z.picked?Source::Choice:Source::Default,false);
    }
    rime_api->free_commit(&commit);z.clear();
  } else {
    z.partialSelection=true;z.changed();
  }
  return true;
}
// The candidate window draws this as badges (WeaselUI/OrangeCellStatusBar.h):
// U+E000 language U+E001 script U+E001 AI phase U+E001 AI label U+E001 hint U+E001 error.
std::wstring RimeWithWeaselHandler::_OrangeCellStatusLine(const orangecell::Composition& z,const orangecell::KeyPreferences& prefs) {
  const std::wstring& st=z.aiStatus;
  const wchar_t* phase=
    st==L"请求中…"?L"waiting":
    (st==L"纠错生成中…"||st==L"助手生成中…"||st==L"表情生成中…")?L"streaming":
    st.rfind(L"✓",0)==0?L"done":
    (st==L"请求失败"||st==L"部分返回"||st==L"连接中断"||st==L"后台未连接")?L"failed":L"idle";
  std::wstring label=st.rfind(L"✓ ",0)==0?st.substr(2):st;
  std::wstring hint;
  const auto language=orangecell::shortcutLabel(z.languageShortcut);
  if(!language.empty())hint=language+(z.chinese?L" → EN":L" → 中");
  const auto ai=orangecell::shortcutLabel(prefs.aiShortcut);
  if(!ai.empty())hint+=(hint.empty()?L"":L" · ")+ai+L" 助手";
  hint+=(hint.empty()?L"":L" · ")+std::wstring(L"Shift+F8 表情");
  const std::wstring sep(1,wchar_t(0xE001));
  return std::wstring(1,wchar_t(0xE000))+(z.chinese?L"zh":L"en")+sep+(z.traditional?L"trad":L"simp")+sep+phase+sep+
         label+sep+hint+sep+z.aiError;
}
bool RimeWithWeaselHandler::_OrangeCellRespond(WeaselSessionId id,EatLine eat) {
  if(!eat)return false;
  auto& z=m_orangecell[id];auto& session=get_session_status(id);
  const auto prefs=orangecell::currentKeyPreferences().value_or(orangecell::KeyPreferences{});
  z.aiStatus=(prefs.aiEnabled||z.manualAi)?m_orangecell_ai.status(id,z.revision):L"手动";
  weasel::CandidateInfo info;info.is_last_page=(z.page+1)*5>=z.candidates.size();
  info.currentPage=int(z.page);info.totalPages=int((z.candidates.size()+4)/5);info.highlighted=int(z.selected%5);
  for(size_t i=z.page*5;i<z.candidates.size()&&i<(z.page+1)*5;i++) {
    info.candies.emplace_back(escape_string(z.candidates[i]));info.comments.emplace_back(escape_string(z.comments[i]));
    info.labels.emplace_back(std::to_wstring(i%5+1));
  }
  std::wstringstream cs;boost::archive::text_woarchive ca(cs);ca<<info;
  std::wstring header=L"action=status,ctx,config,style";
  if(!z.commit.empty())header+=L",commit";header+=L"\n";
  const auto display=z.preedit.empty()?u8tow(z.input):z.preedit;
  const auto cursor=z.preedit.empty()?z.caret:z.preeditCaret;
  std::wstring body=L"status.ascii_mode="+std::wstring(z.chinese?L"0":L"1")+L"\nstatus.disabled=0\nstatus.composing="+std::wstring(z.input.empty()?L"0":L"1")+
    L"\nstatus.schema_id=orangecell\nctx.preedit="+escape_string(display)+L"\nctx.preedit.cursor=0,"+
    std::to_wstring(display.size())+L","+std::to_wstring(cursor)+L"\nctx.aux="+escape_string(_OrangeCellStatusLine(z,prefs))+
    L"\nctx.cand="+cs.str()+L"\nconfig.inline_preedit=0\n";
  auto& style=session.style;style.inline_preedit=false;
  const auto& colors = orangecell::accents(WeaselSharedDataPath().wstring());
  const auto& accent = orangecell::findAccent(colors, m_current_dark_mode ? prefs.darkAccent : prefs.lightAccent);
  const auto rgb = m_current_dark_mode ? accent.dark : accent.light;
  style.hilited_candidate_back_color = style.prevpage_color = style.nextpage_color = orangecell::weaselColor(rgb);
  style.hilited_candidate_text_color = style.hilited_label_text_color =
      style.hilited_comment_text_color = orangecell::accentText(rgb);
  if (m_ui && id == m_active_session) m_ui->style() = style;
  std::wstringstream ss;boost::archive::text_woarchive sa(ss);sa<<style;body+=L"style="+ss.str()+L"\n";
  if(!z.commit.empty()){body+=L"commit="+escape_string(z.commit)+L"\n";z.commit.clear();}
  body+=L".\n";return eat(header)&&eat(body);
}
BOOL RimeWithWeaselHandler::_OrangeCellKey(weasel::KeyEvent key,WeaselSessionId id,EatLine eat) {
  auto& z=m_orangecell[id];int code=key.keycode;
  const auto prefs=orangecell::currentKeyPreferences();
  if(prefs){
    z.enterOriginal=prefs->enterOriginal;z.spaceOriginal=prefs->spaceOriginal;z.segmentation=prefs->wordSegmentation;z.languageShortcut=prefs->languageShortcut;z.scriptShortcut=prefs->scriptShortcut;
    // A settings change can remove the AI prefix. Publish that reorder through
    // the poll so a selection key still refers to the list the user can see.
    if((code==0||z.input.empty())&&z.applyConfiguration(prefs->revision)) {
      _OrangeCellScheduleAi(id, *prefs);
    }
  }
  auto& learner=orangecell::typing::Learner::instance();
  learner.enable(!prefs||prefs->learning);
  learner.settleDue();
  if(code==0) {
    if(!z.commit.empty()||z.refreshPending){z.refreshPending=false;_OrangeCellRespond(id,eat);return TRUE;}
    auto result=m_orangecell_ai.take(id);
    if(!result||result->revision!=z.revision||z.input.empty()) {
      auto current=m_orangecell_ai.status(id,z.revision);
      if(!z.manualAi&&(!prefs||!prefs->aiEnabled))current=L"手动";
      if(!z.input.empty()&&current!=z.aiStatus){z.aiStatus=current;_OrangeCellRespond(id,eat);return TRUE;}
      return FALSE;
    }
    // A finished request releases reserved slots it did not fill.
    if(!result->streaming)z.reserved=0;
    z.aiError=result->error;z.segmentation=result->segmentation;z.enterOriginal=result->enterOriginal;z.spaceOriginal=result->spaceOriginal;z.adopt(result->revision,result->candidates,result->assistantEnabled);_OrangeCellRespond(id,eat);return TRUE;
  }
  const bool emoticons=orangecell::shortcutChord("shift_f8",code,key.mask);
  if(emoticons||orangecell::shortcutChord(prefs?prefs->aiShortcut:"f8",code,key.mask)) {
    z.shortcuts.reset();
    if(z.input.empty())return FALSE;
    z.retryAi(emoticons);
    m_orangecell_ai.submit({id,z.revision,z.partialSelection&&!z.preedit.empty()?wtou8(z.preedit):z.input,
                        z.chinese,z.traditional,z.before,z.after,true,emoticons});
    _OrangeCellRespond(id,eat);
    return TRUE;
  }
  bool ctrl=(key.mask&ibus::CONTROL_MASK)!=0,alt=(key.mask&ibus::MOD1_MASK)!=0;
  auto shortcut=z.shortcuts.process(code,key.mask,GetTickCount64(),z.languageShortcut,z.scriptShortcut);
  if(shortcut!=orangecell::ShortcutAction::None) {
    if(shortcut==orangecell::ShortcutAction::Language)z.language();
    else {z.traditional=!z.traditional;z.changed();}
    _OrangeCellRefresh(id);_OrangeCellRespond(id,eat);return TRUE;
  }
  if(key.mask&ibus::RELEASE_MASK){_OrangeCellRespond(id,eat);return FALSE;}
  // Modifier key-down is not a shortcut by itself. Keep pending text until
  // the actual chord arrives (Ctrl+Enter, Alt+digit, Ctrl+Shift+Space, etc.).
  if(code>=ibus::Shift_L && code<=ibus::Hyper_R) {_OrangeCellRespond(id,eat);return FALSE;}
  // Deleting what was just committed takes the lesson back.
  if(code==ibus::BackSpace&&z.input.empty())learner.withdraw();
  bool changed=false,handled=true;
  if (!ctrl && !(key.mask & (ibus::SHIFT_MASK | ibus::SUPER_MASK)) &&
      code >= '1' && code <= '5' && z.reservedDigit(code - '0')) {
    _OrangeCellRespond(id, eat);
    return TRUE;
  }
  if(ctrl&&code==ibus::Return&&!z.input.empty()) {z.commit=u8tow(z.input);z.clear();changed=true;}
  else if(alt&&!ctrl&&!(key.mask&(ibus::SHIFT_MASK|ibus::SUPER_MASK))&&code>='1'&&code<='5'&&!z.input.empty()&&_OrangeCellChoose(id,z.page*5+size_t(code-'1'))) {changed=true;}
  else if(ctrl||alt||(key.mask&ibus::SUPER_MASK)) {if(!z.input.empty()){z.clear();changed=true;}handled=false;}
  // Number row selects an existing slot only while composing. No global
  // preserved digit keys: idle digits must reach the host application normally.
  else if(!(key.mask&ibus::SHIFT_MASK)&&code>='1'&&code<='5'&&!z.input.empty()&&_OrangeCellChoose(id,z.page*5+size_t(code-'1'))) {changed=true;}
  else if(code>='0'&&code<='9'&&z.input.empty()) handled=false;
  // The numeric keypad remains a way to enter literal digits into composition.
  else if(code>=ibus::KP_0&&code<=ibus::KP_9) {
    if(z.input.empty()) handled=false;
    else {z.insert(char('0'+code-ibus::KP_0));changed=true;}
  }
  else if(code==ibus::Escape&&!z.input.empty()) {z.clear();changed=true;}
  else if(code==ibus::BackSpace&&!z.input.empty()) {z.backspace();changed=true;}
  else if(code==ibus::Delete&&!z.input.empty()) {z.erase();changed=true;}
  else if(code==ibus::Left&&!z.input.empty()) {if(z.caret)--z.caret;}
  else if(code==ibus::Right&&!z.input.empty()) {if(z.caret<z.input.size())++z.caret;}
  else if(code==ibus::Home&&!z.input.empty())z.caret=0;
  else if(code==ibus::End&&!z.input.empty())z.caret=z.input.size();
  else if((code==ibus::Down||code==ibus::Up)&&!z.candidates.empty()) {
    z.selected=(z.selected+z.candidates.size()+(code==ibus::Down?1:-1))%z.candidates.size();z.page=z.selected/5;
  }
  else if(z.originalKey(code==ibus::Return,code==' ')) {z.commit=u8tow(z.input)+(code==' '?L" ":L"");z.clear();changed=true;}
  else if((code==ibus::Return||code==ibus::Tab||(code==' '&&!z.segmentation))&&!z.input.empty()) {_OrangeCellChoose(id,z.selected);changed=true;}
  else if(code>=32&&code<=126&&(code!=' '||!z.input.empty()||z.segmentation)) {z.insert(char(code));changed=true;}
  else handled=false;
  if(changed)_OrangeCellRefresh(id);
  _OrangeCellRespond(id,eat);return handled?TRUE:FALSE;
}

void RimeWithWeaselHandler::UpdateTextContext(const std::wstring& data,DWORD id) {
  auto found=m_orangecell.find(id);if(found==m_orangecell.end())return;
  auto split=data.find(L'\t');if(split==data.npos)return;
  auto decode=[](const std::wstring& hex){std::wstring out;if(hex.size()%4||hex.size()>4000)throw std::runtime_error("context");for(size_t i=0;i<hex.size();i+=4){unsigned n=0;for(size_t j=0;j<4;++j){auto c=hex[i+j];int v=c>=L'0'&&c<=L'9'?c-L'0':c>=L'a'&&c<=L'f'?c-L'a'+10:-1;if(v<0)throw std::runtime_error("context");n=(n<<4)|v;}out+=wchar_t(n);}return wtou8(out);};
  try {
    auto before=decode(data.substr(0,split)),after=decode(data.substr(split+1));auto&z=found->second;
    if(z.before==before&&z.after==after)return;z.before=before;z.after=after;
    // Refresh the queued snapshot without resetting that keypress's debounce.
    // Once sent, the request keeps the snapshot it started with.
    m_orangecell_ai.updateContext(id,z.revision,z.before,z.after);
  }catch(...){ /* Optional editor context must not cancel the current request. */ }
}
