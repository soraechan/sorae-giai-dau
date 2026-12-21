<template>
  <details class="sorae-change-log">
    <summary>Nhật ký chỉnh sửa và quản lý giải (50 thao tác gần nhất)</summary>
    {{#each @entries key="id" as |entry|}}
      <article>
        <strong>{{entry.action}}</strong>
        <small>{{entry.time}} · @{{entry.actor}}</small>
        {{#if entry.reason}}<p>Lý do: {{entry.reason}}</p>{{/if}}
        <ul>
          {{#each entry.changes as |change|}}
            <li><b>{{change.label}}:</b> {{change.before}} → {{change.after}}</li>
          {{/each}}
        </ul>
      </article>
    {{else}}<p>Chưa có nhật ký chỉnh sửa.</p>{{/each}}
  </details>
</template>
