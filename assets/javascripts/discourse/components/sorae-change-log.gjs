<template>
  <details class="sorae-change-log">
    <summary>🕒 Nhật ký thao tác (50 thao tác gần nhất)</summary>
    {{#each @entries key="id" as |entry|}}
      <article>
        <strong>{{entry.action}}</strong>
        <small>{{entry.time}} · @{{entry.actor}}</small>
        {{#if entry.reason}}<p>Lý do: {{entry.reason}}</p>{{/if}}
        <ul>
          {{#each entry.changes as |change|}}
            <li>
              <b>{{change.label}}</b>
              {{#if change.detail}}<span class="sl-audit-detail">{{change.detail}}</span>
              {{else if change.has_before}}
                <div class="sl-audit-values"><span class="sl-audit-before">{{change.before}}</span><span aria-hidden="true">→</span><span class="sl-audit-after">{{change.after}}</span></div>
              {{else if change.has_after}}<span class="sl-audit-detail">{{change.after}}</span>{{/if}}
            </li>
          {{else}}<li>Đã thực hiện thao tác. Nhật ký này không có chi tiết thay đổi.</li>{{/each}}
        </ul>
      </article>
    {{else}}<p>Chưa có nhật ký thao tác.</p>{{/each}}
  </details>
</template>
