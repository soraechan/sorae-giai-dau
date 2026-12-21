import { htmlSafe } from "@ember/template";
import Component from "@glimmer/component";

const sizes = ["small", "normal", "large", "headline"];
const colors = ["default", "teal", "red", "blue", "amber", "green"];
const alignments = ["left", "center", "right"];

export function ruleTextClass(block) {
  const size = sizes.includes(block.size) ? block.size : "normal";
  const color = colors.includes(block.color) ? block.color : "default";
  const align = alignments.includes(block.align) ? block.align : "left";
  return ["sorae-rule-text", "rule-size-" + size, "rule-color-" + color, "rule-align-" + align,
    block.bold ? "rule-bold" : "", block.italic ? "rule-italic" : "", block.underline ? "rule-underline" : ""].join(" ");
}

export default class RulesContent extends Component {
  get cooked() { return htmlSafe(this.args.html || ""); }
  get blocks() {
    return (this.args.blocks || []).map((block) => ({ ...block, image: block.type === "image", css: ruleTextClass(block) }));
  }
  <template>
    <div class="sorae-rules-content">
      {{#if this.blocks.length}}
        {{#each this.blocks as |block|}}
          {{#if block.image}}
            {{#if block.url}}
              <figure class="sorae-rule-image">
                <a href={{block.url}} target="_blank" rel="noopener noreferrer"><img src={{block.url}} alt={{if block.caption block.caption "Ảnh điều lệ giải"}} loading="lazy" /></a>
                {{#if block.caption}}<figcaption>{{block.caption}}</figcaption>{{/if}}
              </figure>
            {{/if}}
          {{else}}
            <div class={{block.css}}>{{block.text}}</div>
          {{/if}}
        {{/each}}
      {{else if @html}}
        <div class="cooked">{{this.cooked}}</div>
      {{else}}
        <p class="sorae-rule-text">{{@plain}}</p>
      {{/if}}
    </div>
  </template>
}
