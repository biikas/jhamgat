package np.groupexpenses.poll;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.chat.ChatService;
import np.groupexpenses.chat.ChatSignals;
import np.groupexpenses.chat.Message;
import np.groupexpenses.chat.MessageRepository;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.poll.PollEntities.*;
import np.groupexpenses.user.UserLookup;
import np.groupexpenses.user.UserSummary;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.Duration;
import java.time.Instant;
import java.util.*;

/**
 * Polls in a chat, like WhatsApp and Viber: a question with 2 to 12 options, one or several answers, votes shown by
 * name or anonymous, an optional closing time, and (if the creator allows) options added by members. People can
 * change or take back their vote until the poll closes. The creator or a chat admin can close it early.
 */
@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class PollController {
    private final PollRepo polls;
    private final OptionRepo options;
    private final VoteRepo votes;
    private final GroupAccess access;
    private final MessageRepository messages;
    private final ChatSignals signals;
    private final ChatService chat;
    private final UserLookup users;
    private final np.groupexpenses.official.OfficialThreads official;

    public record NewPoll(String question, List<String> options, Boolean multiple, Boolean anonymous, Boolean allowAdd,
                          Integer closeInHours, String clientId) {}
    public record VoteIn(List<Long> optionIds) {}
    public record OptionIn(String text) {}

    static final int MAX_OPTIONS = 12;

    @PostMapping("/groups/{gid}/polls")
    @Transactional
    public Map<String, Object> create(@Auth Long me, @PathVariable Long gid, @RequestBody NewPoll in) {
        access.requireActive(gid, me);
        if (official.isOfficialThread(access.group(gid)) && !official.isOfficial(me)) throw ApiException.forbidden("Only Jhamgat can post in this chat.");
        if (in.clientId() != null) {
            var dup = messages.findBySenderIdAndClientId(me, in.clientId());
            if (dup.isPresent() && dup.get().getPollId() != null) return card(me, dup.get().getPollId());
        }
        String q = in.question() == null ? "" : in.question().strip();
        if (q.isEmpty()) throw ApiException.bad("QUESTION", "Ask a question.");
        if (q.length() > 300) throw ApiException.bad("QUESTION", "Questions can be up to 300 characters.");
        List<String> opts = new ArrayList<>();
        Set<String> seen = new HashSet<>();
        for (String o : in.options() == null ? List.<String>of() : in.options()) {
            String t = o == null ? "" : o.strip();
            if (t.isEmpty()) continue;
            if (t.length() > 100) throw ApiException.bad("OPTION", "Options can be up to 100 characters.");
            if (seen.add(t.toLowerCase(Locale.ROOT))) opts.add(t);
        }
        if (opts.size() < 2) throw ApiException.bad("OPTIONS", "Add at least two different options.");
        if (opts.size() > MAX_OPTIONS) throw ApiException.bad("OPTIONS", "A poll can have up to " + MAX_OPTIONS + " options.");
        Integer hours = in.closeInHours();
        if (hours != null && (hours < 1 || hours > 24 * 30)) throw ApiException.bad("CLOSES", "A poll can stay open for up to 30 days.");

        Poll p = new Poll();
        p.setGroupId(gid);
        p.setCreatedBy(me);
        p.setQuestion(q);
        p.setMultiple(Boolean.TRUE.equals(in.multiple()));
        p.setAnonymous(Boolean.TRUE.equals(in.anonymous()));
        p.setAllowAdd(Boolean.TRUE.equals(in.allowAdd()));
        if (hours != null) p.setClosesAt(Instant.now().plus(Duration.ofHours(hours)));
        p = polls.save(p);
        for (int i = 0; i < opts.size(); i++) {
            Option o = new Option();
            o.setPollId(p.getId());
            o.setPosition(i);
            o.setText(opts.get(i));
            o.setAddedBy(me);
            options.save(o);
        }
        Message m = new Message();
        m.setGroupId(gid);
        m.setSenderId(me);
        m.setKind(Message.Kind.TEXT);
        // Apps from before polls show this text; new ones show the poll card.
        m.setBody("📊 Poll: " + q + "\n" + String.join(" · ", opts) + "\nUpdate Jhamgat to vote.");
        m.setPollId(p.getId());
        m.setClientId(in.clientId());
        m = messages.save(m);
        p.setMessageId(m.getId());
        polls.save(p);
        signals.changed(gid);
        chat.notifyMessage(m);
        return card(me, p.getId());
    }

    @GetMapping("/polls/{id}")
    public Map<String, Object> get(@Auth Long me, @PathVariable Long id) {
        load(id, me);
        return card(me, id);
    }

    /** My answer: the options I pick replace my earlier ones. An empty list takes my vote back. */
    @PostMapping("/polls/{id}/vote")
    @Transactional
    public Map<String, Object> vote(@Auth Long me, @PathVariable Long id, @RequestBody VoteIn in) {
        Poll p = load(id, me);
        if (p.isClosedNow()) throw ApiException.conflict("CLOSED", "This poll has closed.");
        Set<Long> valid = new HashSet<>();
        options.findByPollIdOrderByPositionAsc(id).forEach(o -> valid.add(o.getId()));
        Set<Long> picked = new LinkedHashSet<>(in.optionIds() == null ? List.of() : in.optionIds());
        if (!valid.containsAll(picked)) throw ApiException.bad("OPTION", "That option isn't in this poll.");
        if (!p.isMultiple() && picked.size() > 1) throw ApiException.bad("ONE", "Pick one option.");
        List<Vote> mine = votes.findByPollIdAndUserId(id, me);
        for (Vote v : mine) if (!picked.contains(v.getOptionId())) votes.delete(v);
        Set<Long> had = new HashSet<>();
        mine.forEach(v -> had.add(v.getOptionId()));
        for (Long o : picked) {
            if (had.contains(o)) continue;
            Vote v = new Vote();
            v.setPollId(id);
            v.setOptionId(o);
            v.setUserId(me);
            votes.save(v);
        }
        votes.flush();
        signals.changed(p.getGroupId());
        return card(me, id);
    }

    @PostMapping("/polls/{id}/options")
    @Transactional
    public Map<String, Object> addOption(@Auth Long me, @PathVariable Long id, @RequestBody OptionIn in) {
        Poll p = load(id, me);
        if (p.isClosedNow()) throw ApiException.conflict("CLOSED", "This poll has closed.");
        if (!p.isAllowAdd() && !me.equals(p.getCreatedBy())) throw ApiException.forbidden("Only the person who made this poll can add options.");
        String t = in.text() == null ? "" : in.text().strip();
        if (t.isEmpty()) throw ApiException.bad("OPTION", "Type an option.");
        if (t.length() > 100) throw ApiException.bad("OPTION", "Options can be up to 100 characters.");
        List<Option> list = options.findByPollIdOrderByPositionAsc(id);
        if (list.size() >= MAX_OPTIONS) throw ApiException.bad("OPTIONS", "A poll can have up to " + MAX_OPTIONS + " options.");
        if (list.stream().anyMatch(o -> o.getText().equalsIgnoreCase(t))) throw ApiException.conflict("DUPLICATE", "That option is already there.");
        Option o = new Option();
        o.setPollId(id);
        o.setPosition(list.isEmpty() ? 0 : list.get(list.size() - 1).getPosition() + 1);
        o.setText(t);
        o.setAddedBy(me);
        options.save(o);
        signals.changed(p.getGroupId());
        return card(me, id);
    }

    @PostMapping("/polls/{id}/close")
    @Transactional
    public Map<String, Object> close(@Auth Long me, @PathVariable Long id) {
        Poll p = polls.findById(id).orElseThrow(() -> ApiException.notFound("Poll"));
        Membership mem = access.requireActive(p.getGroupId(), me);
        if (!me.equals(p.getCreatedBy()) && !mem.canManage()) throw ApiException.forbidden("Only the person who made this poll or an admin can close it.");
        if (p.getClosedAt() == null) {
            p.setClosedAt(p.getClosesAt() != null && p.getClosesAt().isBefore(Instant.now()) ? p.getClosesAt() : Instant.now());
            polls.save(p);
            signals.changed(p.getGroupId());
        }
        return card(me, id);
    }

    private Poll load(Long id, Long me) {
        Poll p = polls.findById(id).orElseThrow(() -> ApiException.notFound("Poll"));
        access.requireActive(p.getGroupId(), me);
        return p;
    }

    /** The poll as the chat shows it to this person. */
    public Map<String, Object> card(Long viewer, Long pollId) {
        Poll p = polls.findById(pollId).orElse(null);
        if (p == null) return null;
        List<Option> opts = options.findByPollIdOrderByPositionAsc(pollId);
        List<Vote> all = votes.findByPollId(pollId);
        Set<Long> voters = new HashSet<>();
        Map<Long, List<Long>> byOption = new HashMap<>();
        for (Vote v : all) {
            voters.add(v.getUserId());
            byOption.computeIfAbsent(v.getOptionId(), k -> new ArrayList<>()).add(v.getUserId());
        }
        Map<Long, UserSummary> who = p.isAnonymous() || voters.isEmpty() ? Map.of() : users.summaries(voters);
        boolean closed = p.isClosedNow();
        int top = byOption.values().stream().mapToInt(List::size).max().orElse(0);
        List<Map<String, Object>> list = new ArrayList<>();
        for (Option o : opts) {
            List<Long> ids = byOption.getOrDefault(o.getId(), List.of());
            Map<String, Object> x = new LinkedHashMap<>();
            x.put("id", o.getId());
            x.put("text", o.getText());
            x.put("votes", ids.size());
            x.put("mine", ids.contains(viewer));
            x.put("leading", top > 0 && ids.size() == top);
            if (!p.isAnonymous()) {
                List<UserSummary> people = new ArrayList<>();
                ids.stream().sorted(Comparator.comparing((Long id) -> !id.equals(viewer))).forEach(id -> { if (who.containsKey(id)) people.add(who.get(id)); });
                x.put("voters", people);
            }
            list.add(x);
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("id", p.getId());
        out.put("question", p.getQuestion());
        out.put("multiple", p.isMultiple());
        out.put("anonymous", p.isAnonymous());
        out.put("allowAdd", p.isAllowAdd());
        out.put("closesAt", p.getClosesAt());
        out.put("closed", closed);
        out.put("mine", viewer.equals(p.getCreatedBy()));
        out.put("canAdd", !closed && (p.isAllowAdd() || viewer.equals(p.getCreatedBy())) && opts.size() < MAX_OPTIONS);
        out.put("voters", voters.size());
        out.put("voted", voters.contains(viewer));
        out.put("options", list);
        return out;
    }
}
