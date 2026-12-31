/* Xếp lịch đăng group theo rule giãn cách. Hàm thuần — chạy được cả trên trình duyệt lẫn Node (để test).
 * Giờ Việt Nam cố định UTC+7 (không có giờ mùa hè).
 *
 * rule: {maxPerDay, gapMin, gapMax, startHour, endHour, sameGroupDays}
 * groups: [{id, account_id, last_posted_at}]
 * accounts: {id: {max_per_day}}
 * busy: các slot đang có (chưa huỷ): [{account_id, group_id, at, status}]
 * opts: {startDate:'YYYY-MM-DD', now:Date, openers:n, rand:()=>[0,1), horizonDays}
 * → [{group_id, account_id, at:ISO, opener}] + unplaced:[group_id]
 */
(function (root) {
  const TZ = 7 * 3600e3, DAY = 86400e3, MIN = 60e3;
  const ACTIVE = new Set(["planned", "approved", "posted", "pending_review"]);
  const dayKey = (ms) => new Date(ms + TZ).toISOString().slice(0, 10);          // ngày theo giờ VN
  const dayStart = (key) => Date.parse(key + "T00:00:00Z") - TZ;                 // 0h giờ VN → ms UTC
  const addDays = (key, n) => dayKey(dayStart(key) + n * DAY + 12 * 3600e3);

  function plan(rule, groups, accounts, busy, opts) {
    const r = Object.assign({ maxPerDay: 8, gapMin: 25, gapMax: 45, startHour: 8, endHour: 21, sameGroupDays: 3 }, rule || {});
    const rand = opts.rand || Math.random, now = +(opts.now || new Date()), horizon = opts.horizonDays || 60;
    const nOpen = Math.max(1, opts.openers || 1);
    // lịch theo tài khoản / ngày: mảng thời điểm (ms)
    const byAcc = {}, lastByGroup = {};
    const put = (acc, ms) => { const k = dayKey(ms); ((byAcc[acc] = byAcc[acc] || {})[k] = byAcc[acc][k] || []).push(ms); };
    (busy || []).filter((s) => ACTIVE.has(s.status || "planned")).forEach((s) => {
      const ms = Date.parse(s.at); put(s.account_id, ms);
      lastByGroup[s.group_id] = Math.max(lastByGroup[s.group_id] || 0, ms);
    });
    groups.forEach((g) => { if (g.last_posted_at) lastByGroup[g.id] = Math.max(lastByGroup[g.id] || 0, Date.parse(g.last_posted_at)); });

    // xáo trộn thứ tự group để không lần nào cũng đăng cùng một thứ tự
    const order = groups.slice();
    for (let i = order.length - 1; i > 0; i--) { const j = Math.floor(rand() * (i + 1)); [order[i], order[j]] = [order[j], order[i]]; }

    const out = [], unplaced = [];
    let k = 0;
    for (const g of order) {
      const acc = g.account_id, cap = (accounts && accounts[acc] && accounts[acc].max_per_day) || r.maxPerDay;
      let day = opts.startDate || dayKey(now);
      const last = lastByGroup[g.id];
      if (last) { const minDay = addDays(dayKey(last), r.sameGroupDays); if (minDay > day) day = minDay; }
      let placed = null;
      for (let d = 0; d < horizon && !placed; d++, day = addDays(day, 1)) {
        const list = ((byAcc[acc] || {})[day] || []).slice().sort((a, b) => a - b);
        if (list.length >= cap) continue;
        const open = dayStart(day) + r.startHour * 3600e3, close = dayStart(day) + r.endHour * 3600e3;
        let earliest = Math.max(open, now + 10 * MIN);
        // giờ người dùng chọn cho ngày bắt đầu: lượt đầu tiên đúng giờ đó, các lượt sau giãn theo rule
        const pick = d === 0 && opts.startTime && /^\d\d:\d\d$/.test(opts.startTime) ? dayStart(day) + (+opts.startTime.slice(0, 2) * 60 + +opts.startTime.slice(3)) * MIN : null;
        if (pick != null) earliest = Math.max(earliest, pick);
        const gap = () => (r.gapMin + rand() * (r.gapMax - r.gapMin)) * MIN;
        let t = list.length ? Math.max(list[list.length - 1] + gap(), earliest) : (pick != null && pick >= earliest ? pick : earliest + rand() * 30 * MIN);
        if (t < earliest) t = earliest + rand() * 10 * MIN;
        // không được sát bất kỳ bài nào khác của tài khoản này hôm đó
        const clash = (x) => list.some((y) => Math.abs(y - x) < r.gapMin * MIN);
        let tries = 0;
        while (clash(t) && tries++ < 50) t += r.gapMin * MIN;
        if (t > close || clash(t)) continue;
        t = Math.round(t / MIN) * MIN;
        placed = t;
      }
      if (placed == null) { unplaced.push(g.id); continue; }
      put(acc, placed); lastByGroup[g.id] = placed;
      out.push({ group_id: g.id, account_id: acc, at: new Date(placed).toISOString(), opener: k++ % nOpen });
    }
    out.sort((a, b) => a.at < b.at ? -1 : 1);
    return { slots: out, unplaced };
  }

  // kiểm tra 1 lịch có vi phạm rule không (dùng cho test và cảnh báo)
  function check(rule, slots) {
    const r = Object.assign({ maxPerDay: 8, gapMin: 25, startHour: 8, endHour: 21, sameGroupDays: 3 }, rule || {});
    const errs = [], acc = {}, grp = {};
    slots.filter((s) => ACTIVE.has(s.status || "planned")).forEach((s) => {
      const ms = Date.parse(s.at), k = dayKey(ms), h = new Date(ms + TZ).getUTCHours() + new Date(ms + TZ).getUTCMinutes() / 60;
      if (h < r.startHour || h > r.endHour) errs.push("ngoài giờ " + s.at);
      ((acc[s.account_id] = acc[s.account_id] || {})[k] = acc[s.account_id][k] || []).push(ms);
      (grp[s.group_id] = grp[s.group_id] || []).push(ms);
    });
    Object.values(acc).forEach((days) => Object.entries(days).forEach(([k, l]) => {
      if (l.length > r.maxPerDay) errs.push("quá " + r.maxPerDay + " bài ngày " + k);
      l.sort((a, b) => a - b).forEach((x, i) => { if (i && x - l[i - 1] < r.gapMin * MIN - 1) errs.push("sát nhau " + new Date(x).toISOString()); });
    }));
    Object.values(grp).forEach((l) => l.sort((a, b) => a - b).forEach((x, i) => {
      if (i && dayKey(x) < addDays(dayKey(l[i - 1]), r.sameGroupDays)) errs.push("cùng group chưa đủ " + r.sameGroupDays + " ngày");
    }));
    return errs;
  }

  const api = { plan, check, dayKey, dayStart, addDays };
  if (typeof module !== "undefined" && module.exports) module.exports = api; else root.DGSched = api;
})(typeof window !== "undefined" ? window : globalThis);
