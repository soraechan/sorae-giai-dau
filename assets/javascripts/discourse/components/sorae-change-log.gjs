<template>
  <details class="sorae-change-log sl127-audit">
    <summary>◷ Nhật ký chỉnh sửa và quản lý giải (50 thao tác gần nhất)</summary>
    {{#each @entries key="id" as |entry|}}
      <article class={{entry.tone}}>
        <strong>{{entry.icon}} {{entry.action}}</strong>
        <small>{{entry.time}} · @{{entry.actor}}</small>
        {{#if entry.reason}}<p>Lý do: {{entry.reason}}</p>{{/if}}
        <ul>
          {{#each entry.changes as |change|}}
            <li><b>{{change.label}}:</b> {{#if change.added}}{{change.after}}{{else if change.removed}}{{change.before}} → Đã bỏ{{else}}{{change.before}} → {{change.after}}{{/if}}</li>
          {{else}}<li>Đã ghi thao tác; không có nội dung chi tiết để hiển thị.</li>{{/each}}
        </ul>
      </article>
    {{else}}<p>Chưa có nhật ký chỉnh sửa.</p>{{/each}}
  </details>
</template>
